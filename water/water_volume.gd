## water_volume.gd — Autoridad única del agua (F1).
##
## Contrato de `ROADMAP_SEED_WATER_SYSTEM.md` §3.2.
##
## ── Decisión de pertenencia (importante) ───────────────────────────────────
## La pertenencia al volumen se resuelve con el **AABB del `BoxShape3D`** de los
## `CollisionShape3D` hijos, NO con `overlaps_body` ni con el estado del
## `Area3D`. Motivos:
##   • `query_at()` debe ser puro y determinista: mismo punto → mismo resultado,
##     sin depender del orden de ticks ni de si el área ya emitió su señal.
##   • Los tests pueden construir un volumen y consultarlo en el mismo frame,
##     antes de que el servidor de física procese el árbol.
## El `Area3D` sigue existiendo como tipo base para que F4 pueda colgar
## `area_entered` (splash) sin cambiar la jerarquía.
##
## ── Estado de F1 ──────────────────────────────────────────────────────────
## Sin olas: `profile.waves_enabled` es false y `_wave_offset()` devuelve 0.0,
## así que la superficie es un plano en `profile.level_y`. El gancho queda
## escrito para F3.
##
## La lámina se define como la CAJA del colisionador: su cara superior debe
## coincidir con `profile.level_y`. `WaterTool` la construye así.

class_name WaterVolume
extends Area3D

## Dependencias tipadas. `class_name` global no basta aquí: el parser resuelve
## `WaterProfile`/`WaterQuery` en orden de carga, y un archivo que aún no ha
## sido registrado en el índice global rompe la compilación. El preload es
## explícito y determinista.
const WaterProfileScript = preload("res://water/water_profile.gd")
const WaterQueryScript = preload("res://water/water_query.gd")

## Grupo de convención para localizar volúmenes activos (ya usado por el
## proveedor de flotación legado y por los mapas).
const WATER_GROUP := &"water"

enum VolumeMode { AREA = 0, BASIN = 1 }

## Parámetros físicos del agua. Si es null, el volumen es inerte y todas las
## consultas devuelven `valid = false`.
@export var profile: WaterProfileScript = null

## Modo de volumen: AREA (caja con paredes opcionales) o BASIN (cuenca horneada).
@export var mode: int = VolumeMode.AREA

## En modo AREA, dibuja las 4 paredes laterales translúcidas en el borde.
@export var show_walls: bool = true

## Datos horneados del modo BASIN (una sola vez al colocar; consulta O(1)).
var basin_origin_xz: Vector2 = Vector2.ZERO
var basin_cell_size: float = 1.5
var basin_w: int = 0
var basin_h: int = 0
var basin_mask: PackedByteArray = PackedByteArray()
var basin_depths: PackedFloat32Array = PackedFloat32Array()
var basin_volume_m3: float = 0.0

## Si true, las consultas sólo aceptan puntos dentro del AABB del volumen.
## Desactivarlo convierte el volumen en una lámina horizontal infinita a
## `profile.level_y` (útil para océanos de mapa completo). Por defecto false
## para que `valid = false` sea un caso real y testeable.
@export var confine_to_bounds: bool = true

var _bounds_cache: AABB = AABB()
var _bounds_valid: bool = false
var _bounds_signature: String = ""

func _enter_tree() -> void:
	if not is_in_group(WATER_GROUP):
		add_to_group(WATER_GROUP)

func _ready() -> void:
	if not is_in_group(WATER_GROUP):
		add_to_group(WATER_GROUP)
	# El agua no debe interactuar con el vehículo físicamente: sólo responde
	# consultas. Un Area3D sin monitorizar evita coste de señales inútil.
	monitoring = false
	monitorable = false

# ─── API pública (contrato §3.2) ───────────────────────────────────────────

## Altura de la superficie en `world_pos`, en metros absolutos.
## F1: plano en `profile.level_y`. F3 añadirá `_wave_offset()`.
func surface_height_at(world_pos: Vector3) -> float:
	if profile == null:
		return 0.0
	return profile.level_y + _wave_offset(world_pos)

## Consulta completa. Devuelve un `WaterQuery` nuevo; nunca null.
## `valid = false` si el punto queda fuera del volumen o no hay perfil.
func query_at(world_pos: Vector3) -> WaterQueryScript:
	var q := WaterQueryScript.new()
	if profile == null:
		return q
	if confine_to_bounds and not _contains_point(world_pos):
		return q

	q.valid = true
	q.surface_y = surface_height_at(world_pos)
	# Negativo sobre la superficie: decisión clave del contrato (§3.3).
	q.depth = q.surface_y - world_pos.y
	q.is_underwater = q.depth > 0.0
	q.surface_normal = _surface_normal_at(world_pos)
	q.current = current_at(world_pos)
	q.is_dangerous = profile.is_dangerous
	return q

## ¿Está este punto bajo la lámina?
func is_submerged(world_pos: Vector3) -> bool:
	return query_at(world_pos).is_underwater

## Velocidad horizontal del agua en el punto (y = 0).
func current_at(_world_pos: Vector3) -> Vector3:
	if profile == null:
		return Vector3.ZERO
	return Vector3(profile.current_velocity.x, 0.0, profile.current_velocity.z)

## Fracción del AABB que queda bajo la superficie (0..1).
## Sólo se integra en Y: un AABB a 0.5 de altura bajo el agua da 0.5. El
## recorte inferior usa el fondo del volumen, no -INF, para que un volumen
## poco profundo no reporte inmersión que no puede dar.
func submerged_fraction(aabb_world: AABB) -> float:
	if profile == null:
		return 0.0
	var span: float = aabb_world.size.y
	if span <= 0.0:
		return 0.0
	var water_top: float = profile.level_y
	var water_bottom: float = aabb_world.position.y
	var bounds: AABB = _bounds_valid_or_computed()
	if confine_to_bounds and bounds.has_surface():
		water_bottom = maxf(water_bottom, bounds.position.y)
	var sub_top: float = minf(aabb_world.position.y + span, water_top)
	var sub_bottom: float = maxf(aabb_world.position.y, water_bottom)
	var submerged_h: float = maxf(sub_top - sub_bottom, 0.0)
	return clampf(submerged_h / span, 0.0, 1.0)

## Localiza el volumen activo que contiene a `node`.
## Recorre el grupo "water"; entre varios candidatos gana el que contiene la
## posición global del nodo. Devuelve null si ninguno lo contiene.
static func find_for(node: Node) -> WaterVolume:
	if node == null or not node.is_inside_tree():
		return null
	var pos: Vector3 = (node as Node3D).global_position if node is Node3D else Vector3.ZERO
	var tree := node.get_tree()
	if tree == null:
		return null
	var fallback: WaterVolume = null
	for n in tree.get_nodes_in_group(WATER_GROUP):
		var vol := n as WaterVolume
		if vol == null or vol.profile == null:
			continue
		if vol._contains_point(pos):
			return vol
		if fallback == null:
			fallback = vol
	return null

# ─── Construcción / serialización ──────────────────────────────────────────

## Crea el colisionador de caja (si no existe) con la cara superior en
## `profile.level_y` y el centro a `size.y / 2` por debajo.
## Devuelve el `CollisionShape3D` usado.
func configure_box(center_xz: Vector3, size: Vector3) -> CollisionShape3D:
	var level: float = profile.level_y if profile != null else 0.0
	var shape_node := _ensure_shape()
	var box: BoxShape3D = shape_node.shape as BoxShape3D
	box.size = Vector3(maxf(size.x, 0.1), maxf(size.y, 0.1), maxf(size.z, 0.1))
	shape_node.position = Vector3(0.0, -box.size.y * 0.5, 0.0)
	# `global_position` exige estar en el árbol; durante la carga desde JSON el
	# nodo aún puede no estar añadido, así que escribimos `position` (que en un
	# padre sin transformar es equivalente) y explicitamos la cache.
	position = Vector3(center_xz.x, level, center_xz.z)
	_update_preview_mesh(box.size)
	invalidate_bounds()
	return shape_node

## Actualiza la malla translúcida del agua en `y = 0` local (= `profile.level_y`).
## En modo AREA con `show_walls = true`, incluye las 4 paredes laterales del volumen.
func _update_preview_mesh(box_size: Vector3) -> void:
	var mi := _ensure_water_mesh_node()
	if mode == VolumeMode.BASIN and basin_w > 0 and basin_h > 0 and basin_mask.size() == basin_w * basin_h:
		mi.mesh = _build_basin_mesh()
		mi.position = Vector3.ZERO
		return
	if show_walls and box_size.y > 0.1:
		mi.mesh = _build_area_box_mesh(box_size)
		mi.position = Vector3.ZERO
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2(box_size.x, box_size.z)
	mi.mesh = plane
	mi.position = Vector3.ZERO

func _ensure_water_mesh_node() -> MeshInstance3D:
	var mi := get_node_or_null("WaterSurfaceMesh") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "WaterSurfaceMesh"
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.10, 0.46, 0.80, 0.50)
		mat.roughness = 0.10
		mat.metallic = 0.08
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	return mi

func _build_area_box_mesh(box_size: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx: float = box_size.x * 0.5
	var hz: float = box_size.z * 0.5
	var bot: float = -box_size.y
	# Tapa superior (y = 0)
	_emit_quad(st, Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz), Vector3.UP)
	# 4 paredes laterales de borde
	_emit_quad(st, Vector3(-hx, 0, -hz), Vector3(-hx, bot, -hz), Vector3(hx, bot, -hz), Vector3(hx, 0, -hz), Vector3(0, 0, -1))
	_emit_quad(st, Vector3(hx, 0, hz), Vector3(hx, bot, hz), Vector3(-hx, bot, hz), Vector3(-hx, 0, hz), Vector3(0, 0, 1))
	_emit_quad(st, Vector3(-hx, 0, hz), Vector3(-hx, bot, hz), Vector3(-hx, bot, -hz), Vector3(-hx, 0, -hz), Vector3(-1, 0, 0))
	_emit_quad(st, Vector3(hx, 0, -hz), Vector3(hx, bot, -hz), Vector3(hx, bot, hz), Vector3(hx, 0, hz), Vector3(1, 0, 0))
	return st.commit()

func _build_basin_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cs: float = basin_cell_size
	var ox: float = basin_origin_xz.x - position.x
	var oz: float = basin_origin_xz.y - position.z
	for gz in basin_h:
		for gx in basin_w:
			var idx: int = gz * basin_w + gx
			if basin_mask[idx] == 0:
				continue
			var x0: float = ox + float(gx) * cs
			var x1: float = x0 + cs
			var z0: float = oz + float(gz) * cs
			var z1: float = z0 + cs
			var depth: float = basin_depths[idx] if idx < basin_depths.size() else 1.0
			var bot: float = -maxf(depth, 0.2)
			_emit_quad(st, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.UP)
			# Faldones verticales solo en los bordes de la cuenca
			if gx == 0 or basin_mask[idx - 1] == 0:
				_emit_quad(st, Vector3(x0, 0, z1), Vector3(x0, bot, z1), Vector3(x0, bot, z0), Vector3(x0, 0, z0), Vector3(-1, 0, 0))
			if gx == basin_w - 1 or basin_mask[idx + 1] == 0:
				_emit_quad(st, Vector3(x1, 0, z0), Vector3(x1, bot, z0), Vector3(x1, bot, z1), Vector3(x1, 0, z1), Vector3(1, 0, 0))
			if gz == 0 or basin_mask[idx - basin_w] == 0:
				_emit_quad(st, Vector3(x0, 0, z0), Vector3(x0, bot, z0), Vector3(x1, bot, z0), Vector3(x1, 0, z0), Vector3(0, 0, -1))
			if gz == basin_h - 1 or basin_mask[idx + basin_w] == 0:
				_emit_quad(st, Vector3(x1, 0, z1), Vector3(x1, bot, z1), Vector3(x0, bot, z1), Vector3(x0, 0, z1), Vector3(0, 0, 1))
	return st.commit()

static func _emit_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	st.set_normal(n); st.add_vertex(a)
	st.set_normal(n); st.add_vertex(b)
	st.set_normal(n); st.add_vertex(c)
	st.set_normal(n); st.add_vertex(a)
	st.set_normal(n); st.add_vertex(c)
	st.set_normal(n); st.add_vertex(d)

## Aplica una cuenca horneada por WaterBasinBaker (un solo mesh + lookup O(1)).
func apply_baked_basin(data: Dictionary) -> void:
	mode = VolumeMode.BASIN
	if profile == null:
		profile = WaterProfileScript.new()
	profile.level_y = float(data.get("level_y", profile.level_y))
	basin_origin_xz = data.get("origin_xz", Vector2.ZERO)
	basin_cell_size = maxf(float(data.get("cell_size", 1.5)), 0.5)
	basin_w = int(data.get("w", 0))
	basin_h = int(data.get("h", 0))
	basin_mask = data.get("mask", PackedByteArray())
	basin_depths = data.get("depths", PackedFloat32Array())
	basin_volume_m3 = float(data.get("volume_m3", 0.0))
	var max_d: float = maxf(float(data.get("max_depth", 2.0)), 1.0)
	var span_x: float = float(basin_w) * basin_cell_size
	var span_z: float = float(basin_h) * basin_cell_size
	var center := Vector3(basin_origin_xz.x + span_x * 0.5, profile.level_y, basin_origin_xz.y + span_z * 0.5)
	configure_box(center, Vector3(maxf(span_x, 0.5), max_d, maxf(span_z, 0.5)))

## AABB del volumen en coordenadas de mundo.
func get_bounds() -> AABB:
	if not _bounds_valid:
		_recompute_bounds()
	return _bounds_cache

func invalidate_bounds() -> void:
	_bounds_valid = false

## Centro XZ del volumen (para borrar "el más cercano" y para el preview).
func get_center_xz() -> Vector3:
	var b := get_bounds()
	return Vector3(b.get_center().x, profile.level_y if profile != null else 0.0, b.get_center().z)

## Huella XZ (ancho, fondo) en metros.
func get_footprint() -> Vector2:
	var b := get_bounds()
	return Vector2(b.size.x, b.size.z)

func to_dict() -> Dictionary:
	var b := get_bounds()
	var out := {
		"position": { "x": b.get_center().x, "y": profile.level_y if profile != null else 0.0, "z": b.get_center().z },
		"size": { "x": b.size.x, "y": b.size.y, "z": b.size.z },
		"level_y": profile.level_y if profile != null else 0.0,
		"is_dangerous": profile.is_dangerous if profile != null else false,
		"mode": mode,
		"show_walls": show_walls,
		"profile": profile.to_dict() if profile != null else {},
	}
	if mode == VolumeMode.BASIN and basin_w > 0 and basin_h > 0:
		out["basin"] = {
			"origin_x": basin_origin_xz.x,
			"origin_z": basin_origin_xz.y,
			"cell_size": basin_cell_size,
			"w": basin_w,
			"h": basin_h,
			"mask_b64": Marshalls.raw_to_base64(basin_mask),
			"depths_b64": Marshalls.raw_to_base64(basin_depths.to_byte_array()),
			"volume_m3": basin_volume_m3,
		}
	return out

## Aplica un diccionario de `to_dict()`. Campos ausentes se ignoran: un JSON
## antiguo o parcial carga sin error.
func apply_dict(d: Dictionary) -> void:
	if profile == null:
		profile = WaterProfileScript.new()
	if d.has("profile") and d["profile"] is Dictionary:
		profile.apply_dict(d["profile"])
	# Los campos de primer nivel mandan sobre los del perfil (son los que
	# lee un humano editando el JSON).
	profile.level_y = float(d.get("level_y", profile.level_y))
	profile.is_dangerous = bool(d.get("is_dangerous", profile.is_dangerous))
	mode = int(d.get("mode", VolumeMode.AREA))
	show_walls = bool(d.get("show_walls", true))
	if mode == VolumeMode.BASIN and d.has("basin") and d["basin"] is Dictionary:
		var bd: Dictionary = d["basin"]
		basin_origin_xz = Vector2(float(bd.get("origin_x", 0.0)), float(bd.get("origin_z", 0.0)))
		basin_cell_size = maxf(float(bd.get("cell_size", 1.5)), 0.5)
		basin_w = int(bd.get("w", 0))
		basin_h = int(bd.get("h", 0))
		basin_mask = Marshalls.base64_to_raw(str(bd.get("mask_b64", "")))
		var raw_d := Marshalls.base64_to_raw(str(bd.get("depths_b64", "")))
		basin_depths = raw_d.to_float32_array() if not raw_d.is_empty() else PackedFloat32Array()
		basin_volume_m3 = float(bd.get("volume_m3", 0.0))

	var p: Dictionary = d.get("position", {})
	var center := Vector3(float(p.get("x", 0.0)), profile.level_y, float(p.get("z", 0.0)))
	var s: Dictionary = d.get("size", {})
	var size := Vector3(float(s.get("x", 120.0)), float(s.get("y", 40.0)), float(s.get("z", 120.0)))
	configure_box(center, size)

# ─── Internos ──────────────────────────────────────────────────────────────

## Hook de oleaje (F3). Devuelve 0.0 mientras `waves_enabled` sea false.
func _wave_offset(_world_pos: Vector3) -> float:
	if profile == null or not profile.waves_enabled:
		return 0.0
	# F3: seno direccional + FastNoiseLite de baja amplitud.
	return 0.0

## Hook de normal de superficie (F3). Plana en F1.
func _surface_normal_at(_world_pos: Vector3) -> Vector3:
	return Vector3.UP

## ¿Cae `p` dentro de la HUELLA del volumen?
##
## Contrato (F1, decisión A): la contención es **sólo horizontal**. La caja es
## un footprint XZ; verticalmente el volumen no está acotado, así que un punto
## sobre la lámina dentro de la huella sigue siendo válido y reporta `depth`
## negativo. Sin esto, un vehículo flotando sobre el lago perdería su
## referencia de agua justo cuando más la necesita.
##
## El test es contra el colisionador real en su espacio LOCAL, no contra
## `get_bounds()`: ese AABB está alineado a ejes y fusiona los hijos, de modo
## que una huella rotada se convertiría en su envolvente y la Y volvería a
## participar en la validez. Invirtiendo el transform la prueba es exacta para
## cualquier rotación y sigue siendo O(1).
func _contains_point(p: Vector3) -> bool:
	if mode == VolumeMode.BASIN and basin_w > 0 and basin_h > 0 and basin_mask.size() == basin_w * basin_h:
		var gx: int = int(floor((p.x - basin_origin_xz.x) / basin_cell_size))
		var gz: int = int(floor((p.z - basin_origin_xz.y) / basin_cell_size))
		if gx < 0 or gx >= basin_w or gz < 0 or gz >= basin_h:
			return false
		return basin_mask[gz * basin_w + gx] != 0
	var shape_node := _find_shape()
	if shape_node == null:
		return false
	var box: BoxShape3D = shape_node.shape as BoxShape3D
	if box == null:
		return false
	var local: Vector3 = _safe_global_transform(shape_node).affine_inverse() * p
	var half_x: float = box.size.x * 0.5
	var half_z: float = box.size.z * 0.5
	return absf(local.x) <= half_x and absf(local.z) <= half_z

func _bounds_valid_or_computed() -> AABB:
	if not _bounds_valid:
		_recompute_bounds()
	return _bounds_cache

## Colisionador de caja existente, o null. No muta el árbol: consultar el
## volumen (`query_at`, `find_for`) nunca debe crear nodos como efecto lateral.
func _find_shape() -> CollisionShape3D:
	for child in get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			return child as CollisionShape3D
	return null

func _ensure_shape() -> CollisionShape3D:
	var existing := _find_shape()
	if existing != null:
		return existing
	var cs := CollisionShape3D.new()
	cs.name = "WaterShape"
	cs.shape = BoxShape3D.new()
	add_child(cs)
	return cs

func _recompute_bounds() -> void:
	var self_xf: Transform3D = _safe_global_transform(self)
	_bounds_signature = var_to_str(self_xf.basis) + var_to_str(self_xf.origin)
	var combined := AABB()
	var has := false
	for child in get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			var box: BoxShape3D = child.shape
			var half: Vector3 = box.size * 0.5
			var local := AABB(-half, box.size)
			var world: AABB = _transform_aabb(_safe_global_transform(child), local)
			if not has:
				combined = world
				has = true
			else:
				combined = combined.merge(world)
	if not has:
		# Sin colisionador: volumen degenerado (nunca contiene puntos).
		combined = AABB(self_xf.origin, Vector3.ZERO)
	_bounds_cache = combined
	_bounds_valid = true

## `global_transform` es inválido fuera del árbol (Godot devuelve sin avisar
## una identidad). Para que `query_at()` sea usable antes de añadir el nodo —
## p. ej. al cargar un mapa — componemos el transform local hacia arriba.
static func _safe_global_transform(n: Node3D) -> Transform3D:
	if n.is_inside_tree():
		return n.global_transform
	var xf: Transform3D = n.transform
	var p: Node = n.get_parent()
	while p != null:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf

static func _transform_aabb(xf: Transform3D, a: AABB) -> AABB:
	var c: Array[Vector3] = [
		a.position,
		a.position + Vector3(a.size.x, 0.0, 0.0),
		a.position + Vector3(0.0, a.size.y, 0.0),
		a.position + Vector3(0.0, 0.0, a.size.z),
		a.position + Vector3(a.size.x, a.size.y, 0.0),
		a.position + Vector3(a.size.x, 0.0, a.size.z),
		a.position + Vector3(0.0, a.size.y, a.size.z),
		a.position + a.size,
	]
	var mn: Vector3 = xf * c[0]
	var mx: Vector3 = mn
	for i in range(1, c.size()):
		var p: Vector3 = xf * c[i]
		mn = mn.min(p)
		mx = mx.max(p)
	return AABB(mn, mx - mn)
