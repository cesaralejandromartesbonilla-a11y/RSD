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
## ── Estado de F1/F3 ───────────────────────────────────────────────────────
## Con `profile.waves_enabled = false` (por defecto) `_wave_offset()` devuelve
## 0.0 y la superficie es un plano en `profile.level_y` (F1 intacto). Con
## oleaje activo (F3) la superficie se evalúa con `water_waves.gd` y la malla
## superior se desplaza con el mismo shader/reloj, mientras las paredes quedan
## verticales.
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
const WaterWaves = preload("res://water/water_waves.gd")

const WAVE_SHADER_PATH := "res://water/water_wave_surface.gdshader"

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

## Reloj del oleaje (F3). Alimenta a la vez `query_at()` y el uniform del
## shader, para que física y visual no se desincronicen.
var wave_time: float = 0.0

var _flat_material: StandardMaterial3D = null
var _wave_material: ShaderMaterial = null
var _waves_visual_active: bool = false
var _last_box_size: Vector3 = Vector3.ZERO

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

func _needs_animated_surface() -> bool:
	if profile == null:
		return false
	if profile.waves_enabled:
		return true
	var cv := Vector2(profile.current_velocity.x, profile.current_velocity.z)
	return cv.length_squared() > 0.001

func _process(delta: float) -> void:
	if profile == null:
		return
	var anim: bool = _needs_animated_surface()
	if anim:
		wave_time += delta
		# Reconstruir una vez al activarse (la malla plana no tiene suficientes
		# vértices para el shader). Después sólo se actualiza el reloj y flujo.
		if not _waves_visual_active:
			_waves_visual_active = true
			_update_preview_mesh(_last_box_size)
		else:
			_push_wave_params()
	elif _waves_visual_active:
		_waves_visual_active = false
		_update_preview_mesh(_last_box_size)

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
	var water_top: float = surface_height_at(aabb_world.get_center())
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
## La superficie y las paredes son nodos separados: el oleaje (F3) sólo
## desplaza la superficie, mientras las paredes quedan verticales.
func _update_preview_mesh(box_size: Vector3) -> void:
	_last_box_size = box_size
	var mi := _ensure_water_mesh_node()
	mi.position = Vector3.ZERO
	if _has_basin():
		mi.mesh = _build_basin_surface_mesh()
	else:
		mi.mesh = _build_area_surface_mesh(box_size)

	var walls := _ensure_walls_mesh_node()
	walls.position = Vector3.ZERO
	if _has_basin():
		walls.mesh = _build_basin_walls_mesh()
	elif show_walls and box_size.y > 0.1:
		walls.mesh = _build_area_walls_mesh(box_size)
	else:
		walls.mesh = null
	walls.visible = walls.mesh != null
	_apply_surface_material()

func _has_basin() -> bool:
	return mode == VolumeMode.BASIN and basin_w > 0 and basin_h > 0 \
		and basin_mask.size() == basin_w * basin_h

func _ensure_flat_material() -> StandardMaterial3D:
	if _flat_material == null:
		_flat_material = StandardMaterial3D.new()
		_flat_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flat_material.albedo_color = Color(0.10, 0.46, 0.80, 0.50)
		_flat_material.roughness = 0.10
		_flat_material.metallic = 0.08
		_flat_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _flat_material

func _ensure_water_mesh_node() -> MeshInstance3D:
	var mi := get_node_or_null("WaterSurfaceMesh") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "WaterSurfaceMesh"
		mi.material_override = _ensure_flat_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	return mi

func _ensure_walls_mesh_node() -> MeshInstance3D:
	var mi := get_node_or_null("WaterWallsMesh") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "WaterWallsMesh"
		mi.material_override = _ensure_flat_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	return mi

## Superficie AREA: plano con subdivisiones suficientes para que el shader de
## oleaje tenga vértices que desplazar. Sin olas se deja el plano mínimo.
func _build_area_surface_mesh(box_size: Vector3) -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(maxf(box_size.x, 0.1), maxf(box_size.z, 0.1))
	if profile != null and profile.waves_enabled:
		var target: float = maxf(profile.wave_length / 6.0, 1.0)
		plane.subdivide_width = clampi(int(round(plane.size.x / target)), 2, 64)
		plane.subdivide_depth = clampi(int(round(plane.size.y / target)), 2, 64)
	return plane

func _build_area_walls_mesh(box_size: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx: float = box_size.x * 0.5
	var hz: float = box_size.z * 0.5
	var bot: float = -box_size.y
	_emit_quad(st, Vector3(-hx, 0, -hz), Vector3(-hx, bot, -hz), Vector3(hx, bot, -hz), Vector3(hx, 0, -hz), Vector3(0, 0, -1))
	_emit_quad(st, Vector3(hx, 0, hz), Vector3(hx, bot, hz), Vector3(-hx, bot, hz), Vector3(-hx, 0, hz), Vector3(0, 0, 1))
	_emit_quad(st, Vector3(-hx, 0, hz), Vector3(-hx, bot, hz), Vector3(-hx, bot, -hz), Vector3(-hx, 0, -hz), Vector3(-1, 0, 0))
	_emit_quad(st, Vector3(hx, 0, -hz), Vector3(hx, bot, -hz), Vector3(hx, bot, hz), Vector3(hx, 0, hz), Vector3(1, 0, 0))
	return st.commit()

## Superficie BASIN: una quad por celda con agua (misma resolución que la
## rejilla horneada, suficiente para el oleaje sin subdividir más).
func _build_basin_surface_mesh() -> ArrayMesh:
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
			_emit_quad(st, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.UP)
	return st.commit()

## Faldones verticales sólo en los bordes de la cuenca.
func _build_basin_walls_mesh() -> ArrayMesh:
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
			if gx == 0 or basin_mask[idx - 1] == 0:
				_emit_quad(st, Vector3(x0, 0, z1), Vector3(x0, bot, z1), Vector3(x0, bot, z0), Vector3(x0, 0, z0), Vector3(-1, 0, 0))
			if gx == basin_w - 1 or basin_mask[idx + 1] == 0:
				_emit_quad(st, Vector3(x1, 0, z0), Vector3(x1, bot, z0), Vector3(x1, bot, z1), Vector3(x1, 0, z1), Vector3(1, 0, 0))
			if gz == 0 or basin_mask[idx - basin_w] == 0:
				_emit_quad(st, Vector3(x0, 0, z0), Vector3(x0, bot, z0), Vector3(x1, bot, z0), Vector3(x1, 0, z0), Vector3(0, 0, -1))
			if gz == basin_h - 1 or basin_mask[idx + basin_w] == 0:
				_emit_quad(st, Vector3(x1, 0, z1), Vector3(x1, bot, z1), Vector3(x0, bot, z1), Vector3(x0, 0, z1), Vector3(0, 0, 1))
	return st.commit()

# ─── Material y sincronía del oleaje (F3) ──────────────────────────────────

func _apply_surface_material() -> void:
	var mi := _ensure_water_mesh_node()
	if _needs_animated_surface():
		var mat := _ensure_wave_material()
		if mat != null:
			mi.material_override = mat
			_waves_visual_active = true
			_push_wave_params()
			return
	mi.material_override = _ensure_flat_material()
	_waves_visual_active = false

func _ensure_wave_material() -> ShaderMaterial:
	if _wave_material != null:
		return _wave_material
	var shader: Shader = load(WAVE_SHADER_PATH) as Shader
	if shader == null:
		push_warning("WaterVolume: no se pudo cargar %s; se usa superficie plana." % WAVE_SHADER_PATH)
		return null
	_wave_material = ShaderMaterial.new()
	_wave_material.shader = shader
	return _wave_material

## Vuelca TODOS los parámetros al shader cada frame: así editar la amplitud o
## la dirección en el inspector se refleja al instante y el reloj visual sigue
## exactamente al de `query_at()`.
func _push_wave_params() -> void:
	if _wave_material == null or profile == null:
		return
	var eff_height: float = maxf(profile.wave_height, 0.0) if profile.waves_enabled else 0.0
	_wave_material.set_shader_parameter("wave_height", eff_height)
	_wave_material.set_shader_parameter("wave_length", maxf(profile.wave_length, 0.01))
	_wave_material.set_shader_parameter("wave_speed", profile.wave_speed)
	_wave_material.set_shader_parameter("wave_direction", profile.wave_direction)
	_wave_material.set_shader_parameter("current_flow", Vector2(profile.current_velocity.x, profile.current_velocity.z))
	_wave_material.set_shader_parameter("wave_time", wave_time)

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
func _wave_offset(world_pos: Vector3) -> float:
	if profile == null or not profile.waves_enabled:
		return 0.0
	return WaterWaves.offset_at(world_pos, profile, wave_time)

## Normal de superficie (F3). `Vector3.UP` cuando el oleaje está apagado.
func _surface_normal_at(world_pos: Vector3) -> Vector3:
	if profile == null or not profile.waves_enabled:
		return Vector3.UP
	return WaterWaves.normal_at(world_pos, profile, wave_time)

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
