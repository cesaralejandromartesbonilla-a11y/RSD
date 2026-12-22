#==============================================================================
# Archivo: res://map_editor/water_tool.gd
# Descripción: Herramienta de agua del editor de terreno (Stage 2 del sistema
#              de agua, ver docs/roadmaps/ROADMAP_SEED_WATER_SYSTEM.md).
#
#              Coloca WaterVolume sobre el terreno. Sólo produce rotación YAW
#              (la superficie es un plano horizontal global en `level_y`; con
#              pitch/roll la lámina y el volumen dejarían de coincidir).
#
# ── CONTROLES ─────────────────────────────────────────────────────────────
#   Clic izquierdo  : coloca un volumen con `level_y` = altura del impacto y
#                     huella = `pending_footprint` (default 120 m).
#   Scroll          : escala la huella XZ (uniforme) del volumen bajo el
#                     cursor; si no hay ninguno, ajusta el default pendiente.
#   Alt + Scroll    : sube/baja `level_y` del volumen bajo el cursor
#                     (paso `LEVEL_STEP` = 0.5 m).
#   Clic derecho    : elimina el volumen más cercano al cursor (dentro de su
#                     propia huella + `DELETE_MARGIN`). Si no borra nada, el
#                     evento NO se consume y la cámara puede orbitar.
#   Supr / X        : elimina el volumen más cercano (mismo criterio).
#   C               : cicla la CORRIENTE del volumen bajo el cursor (Agua F2).
#   V               : cicla el ARRASTRE (lineal/cuadrático) del volumen
#                     bajo el cursor (Agua F2).
#   O               : activa/desactiva el OLEAJE del volumen bajo el cursor
#                     (Agua F3). Apagado por defecto.
#
# ── CONTENEDOR ────────────────────────────────────────────────────────────
#   Los volúmenes viven bajo un nodo `WaterVolumes` hijo de `_world_root`
#   del editor, para que `save_map`/`load_map` los encuentren y para que
#   limpiar el terreno los elimine con el resto del mundo.
#
# ── NOTA DE TIMING (grupo "water") ────────────────────────────────────────
#   `WaterVolume` se registra en el grupo "water" desde su `_enter_tree()`.
#   Al hacer `add_child()` sobre un contenedor que YA está en el árbol, el
#   registro es inmediato. Pero si se reconstruyen volúmenes durante
#   `load_map` antes de que el world_root esté en el árbol, el grupo no se
#   resuelve hasta el primer frame procesado. Por eso `deserialize()` no
#   consulta el grupo: opera sobre los hijos directos del contenedor.
#==============================================================================
class_name WaterTool
extends RefCounted

const WaterVolumeScript = preload("res://water/water_volume.gd")
const WaterProfileScript = preload("res://water/water_profile.gd")
const WaterBasinBakerScript = preload("res://water/water_basin_baker.gd")

enum WaterMode { AREA = 0, FILL_BASIN = 1 }

const CONTAINER_NAME := "WaterVolumes"

## Huella XZ por defecto (metros). 120 m deja el caso `valid = false` real y
## testeable: un punto a 200 m del centro queda fuera.
const DEFAULT_FOOTPRINT := 120.0
## Calado por defecto (metros). Sólo acota `submerged_fraction`, no la validez.
const DEFAULT_DEPTH := 40.0
const MIN_FOOTPRINT := 8.0
const MAX_FOOTPRINT := 600.0
const MIN_DEPTH := 4.0
const MAX_DEPTH := 200.0

## Factor multiplicativo de la huella por muesca de scroll.
const SCALE_STEP := 1.15
## Paso vertical por muesca de Alt+scroll (metros).
const LEVEL_STEP := 0.5
## Margen extra al buscar "el volumen más cercano" bajo el cursor.
const DELETE_MARGIN := 8.0

## Corrientes de un clic (F2). El ciclo rota la dirección para poder trazar
## ríos en los 4 sentidos cardinales sin escribir números a mano.
const CURRENT_PRESETS: Array[Vector3] = [
	Vector3.ZERO,
	Vector3(2.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 2.0),
	Vector3(-2.0, 0.0, 0.0),
	Vector3(0.0, 0.0, -2.0),
	Vector3(5.0, 0.0, 0.0),
]

## Pares (drag_linear, drag_quadratic). 0,0 = agua sin fricción (sólo
## flotabilidad), útil para pruebas y piscinas de juguete.
const DRAG_PRESETS: Array[Vector2] = [
	Vector2(1.6, 0.05),
	Vector2(0.8, 0.015),
	Vector2(3.0, 0.15),
	Vector2(0.0, 0.0),
]

## Huella XZ que usará el próximo volumen colocado.
var pending_footprint: float = DEFAULT_FOOTPRINT
## Calado del próximo volumen colocado.
var pending_depth: float = DEFAULT_DEPTH
## Modo activo: AREA (caja con paredes) o FILL_BASIN (cuenca horneada por BFS).
var water_mode: int = WaterMode.AREA
## Si true, el modo AREA dibuja las 4 paredes laterales translúcidas.
var area_walls_enabled: bool = true

func toggle_mode() -> int:
	water_mode = WaterMode.FILL_BASIN if water_mode == WaterMode.AREA else WaterMode.AREA
	return water_mode

func toggle_area_walls() -> bool:
	area_walls_enabled = not area_walls_enabled
	return area_walls_enabled

# ─── Contenedor ────────────────────────────────────────────────────────────

## Devuelve (creándolo si hace falta) el nodo `WaterVolumes` bajo `world_root`.
func get_container(world_root: Node, create: bool = true) -> Node3D:
	if world_root == null:
		return null
	var existing := world_root.get_node_or_null(CONTAINER_NAME) as Node3D
	if existing != null:
		return existing
	if not create:
		return null
	var c := Node3D.new()
	c.name = CONTAINER_NAME
	world_root.add_child(c)
	return c

## Volúmenes vivos bajo el contenedor (sin depender del grupo, ver cabecera).
func get_volumes(world_root: Node) -> Array:
	var out: Array = []
	var c := get_container(world_root, false)
	if c == null:
		return out
	for child in c.get_children():
		if child is WaterVolumeScript:
			out.append(child)
	return out

# ─── Colocación ────────────────────────────────────────────────────────────

## Coloca un volumen centrado en `hit_pos.xz` con la lámina en `hit_pos.y`.
## Devuelve el `WaterVolume` creado (nunca null si world_root es válido).
func place_at(world_root: Node, hit_pos: Vector3) -> WaterVolumeScript:
	var c := get_container(world_root, true)
	if c == null:
		return null
	var vol = WaterVolumeScript.new()
	vol.name = "Water_%d" % Time.get_ticks_usec()
	var prof = WaterProfileScript.new()
	prof.level_y = hit_pos.y
	vol.profile = prof
	vol.mode = WaterVolumeScript.VolumeMode.AREA
	vol.show_walls = area_walls_enabled
	c.add_child(vol)
	_apply_size(vol, Vector3(pending_footprint, pending_depth, pending_footprint))
	vol.configure_box(hit_pos, Vector3(pending_footprint, pending_depth, pending_footprint))
	return vol

## Modo 2 — Rellenar hueco (horneado único): estima el labio de la cuenca,
## ejecuta flood-fill 2D contra el terreno y crea un WaterVolume cocinado.
## Devuelve { "ok": bool, "volume": WaterVolume, "reason": String, "volume_m3": float, "cell_count": int }.
func place_basin_at(world_root: Node, space: PhysicsDirectSpaceState3D, hit_pos: Vector3) -> Dictionary:
	var c := get_container(world_root, true)
	if c == null:
		return { "ok": false, "volume": null, "reason": "Sin contenedor de agua." }
	var level_y: float = WaterBasinBakerScript.estimate_basin_level(space, hit_pos)
	var baked: Dictionary = WaterBasinBakerScript.bake_from_seed(space, hit_pos, level_y)
	if not baked.get("ok", false):
		return { "ok": false, "volume": null, "reason": str(baked.get("reason", "No se pudo hornear la cuenca.")) }
	var vol = WaterVolumeScript.new()
	vol.name = "WaterBasin_%d" % Time.get_ticks_usec()
	var prof = WaterProfileScript.new()
	prof.level_y = float(baked["level_y"])
	vol.profile = prof
	c.add_child(vol)
	vol.apply_baked_basin(baked)
	return {
		"ok": true,
		"volume": vol,
		"volume_m3": float(baked.get("volume_m3", 0.0)),
		"cell_count": int(baked.get("cell_count", 0)),
		"overflowed": bool(baked.get("overflowed", false)),
	}

# ─── Ajustes ───────────────────────────────────────────────────────────────

## Escala la huella XZ del volumen `vol` (o del default si es null).
## `direction` == +1 agranda, -1 reduce. Uniforme en X y Z.
func scale_volume(vol, direction: float) -> void:
	var f: float = SCALE_STEP if direction > 0.0 else 1.0 / SCALE_STEP
	if vol == null:
		pending_footprint = clampf(pending_footprint * f, MIN_FOOTPRINT, MAX_FOOTPRINT)
		return
	var fp: Vector2 = vol.get_footprint()
	var new_fp: float = clampf(fp.x * f, MIN_FOOTPRINT, MAX_FOOTPRINT)
	var depth: float = maxf(vol.get_bounds().size.y, MIN_DEPTH)
	var center: Vector3 = vol.get_center_xz()
	_apply_size(vol, Vector3(new_fp, depth, new_fp))
	vol.configure_box(center, Vector3(new_fp, depth, new_fp))
	# El próximo volumen hereda el tamaño que el usuario acaba de elegir.
	pending_footprint = new_fp
	pending_depth = depth

## Sube/baja la lámina de `vol` en `direction * LEVEL_STEP` metros.
func adjust_level(vol, direction: float) -> void:
	if vol == null or vol.profile == null:
		return
	vol.profile.level_y += direction * LEVEL_STEP
	var depth: float = maxf(vol.get_bounds().size.y, MIN_DEPTH)
	var center: Vector3 = vol.get_center_xz()
	vol.configure_box(center, Vector3(vol.get_footprint().x, depth, vol.get_footprint().y))

# ─── Corriente y arrastre (Agua F2) ────────────────────────────────────────

## Avanza `current_velocity` al siguiente preset. Devuelve la corriente
## aplicada (Vector3.ZERO si no hay volumen/perfil). Si el valor actual no es
## un preset, el ciclo empieza por el primero.
func cycle_current(vol) -> Vector3:
	if vol == null or vol.profile == null:
		return Vector3.ZERO
	var cur: Vector3 = vol.profile.current_velocity
	cur.y = 0.0
	var idx: int = _index_of_vector(cur)
	var next: Vector3 = CURRENT_PRESETS[(idx + 1) % CURRENT_PRESETS.size()]
	vol.profile.current_velocity = next
	return next

## Avanza `(drag_linear, drag_quadratic)` al siguiente preset de viscosidad.
## Devuelve el par aplicado (Vector2.ZERO si no hay volumen/perfil).
func cycle_drag(vol) -> Vector2:
	if vol == null or vol.profile == null:
		return Vector2.ZERO
	var current := Vector2(vol.profile.drag_linear, vol.profile.drag_quadratic)
	var idx: int = _index_of_drag(current)
	var next: Vector2 = DRAG_PRESETS[(idx + 1) % DRAG_PRESETS.size()]
	vol.profile.drag_linear = next.x
	vol.profile.drag_quadratic = next.y
	return next

func _index_of_vector(v: Vector3) -> int:
	for i in CURRENT_PRESETS.size():
		if CURRENT_PRESETS[i].is_equal_approx(v):
			return i
	return -1

func _index_of_drag(v: Vector2) -> int:
	for i in DRAG_PRESETS.size():
		if DRAG_PRESETS[i].is_equal_approx(v):
			return i
	return -1

## Alterna el oleaje (F3) del volumen. Devuelve el nuevo estado.
## Las olas nacen apagadas: activarlas es una decisión explícita del mapa.
func toggle_waves(vol) -> bool:
	if vol == null or vol.profile == null:
		return false
	vol.profile.waves_enabled = not vol.profile.waves_enabled
	return vol.profile.waves_enabled

# ─── Borrado ───────────────────────────────────────────────────────────────

## Volumen cuyo centro XZ está más cerca de `from_pos`, dentro de su huella
## + `DELETE_MARGIN`. Devuelve null si no hay ninguno.
func find_nearest(world_root: Node, from_pos: Vector3):
	var best = null
	var best_d: float = INF
	for v in get_volumes(world_root):
		var center: Vector3 = v.get_center_xz()
		var d: float = Vector2(center.x - from_pos.x, center.z - from_pos.z).length()
		var reach: float = maxf(v.get_footprint().x, v.get_footprint().y) * 0.5 + DELETE_MARGIN
		if d <= reach and d < best_d:
			best_d = d
			best = v
	return best

## Elimina el volumen más cercano a `from_pos`. Devuelve true si borró algo.
func remove_nearest(world_root: Node, from_pos: Vector3) -> bool:
	var v = find_nearest(world_root, from_pos)
	if v == null:
		return false
	v.get_parent().remove_child(v)
	v.queue_free()
	return true

func clear_all(world_root: Node) -> void:
	var c := get_container(world_root, false)
	if c == null:
		return
	for ch in c.get_children():
		ch.queue_free()

# ─── Serialización ─────────────────────────────────────────────────────────
## Esquema (mismo estilo que carreteras / estructuras: Array de Dictionary):
##   [
##     {
##       "position": {"x","y","z"},   # centro XZ + level_y
##       "size":     {"x","y","z"},   # footprint XZ + calado Y
##       "level_y":  float,
##       "is_dangerous": bool,
##       "profile": { level_y, is_dangerous, waves_enabled, wave_height,
##                    wave_length, wave_speed, wave_direction:{x,y},
##                    drag_linear, drag_quadratic,
##                    drag_lateral_multiplier, drag_vertical_multiplier,
##                    current_velocity:{x,y,z} }
##     }, ...
##   ]
## Se delega en `WaterVolume.to_dict()`: no hay un segundo esquema.
func serialize(world_root: Node) -> Array:
	var out: Array = []
	for v in get_volumes(world_root):
		out.append(v.to_dict())
	return out

## Reconstruye los volúmenes desde `arr`. Retrocompatible: un Array vacío o
## ausente deja la escena sin agua y sin error.
func deserialize(world_root: Node, arr: Array) -> void:
	clear_all(world_root)
	if arr == null or arr.is_empty():
		return
	var c := get_container(world_root, true)
	if c == null:
		return
	for entry in arr:
		if not (entry is Dictionary):
			continue
		var vol = WaterVolumeScript.new()
		vol.name = "Water_%d" % Time.get_ticks_usec()
		vol.profile = WaterProfileScript.new()
		c.add_child(vol)
		vol.apply_dict(entry)

# ─── Internos ──────────────────────────────────────────────────────────────

func _apply_size(vol, size: Vector3) -> void:
	vol.configure_box(vol.get_center_xz(), size)
