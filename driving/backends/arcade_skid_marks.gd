## arcade_skid_marks.gd — Marcas breves de neumático (Arcade A4).
##
## Un único `MultiMeshInstance3D` con un pool fijo de quads en el suelo. Las
## marcas se van sobrescribiendo en anillo: la estela es "breve" por diseño y
## el coste queda acotado (sin nodos por marca ni texturas).
##
## `top_level = true` para que las marcas queden en coordenadas de MUNDO aunque
## el nodo cuelgue del vehículo: el vehículo se aleja y las marcas se quedan.
##
## Cada rueda tiene su propio espaciado (`MARK_SPACING`) para no saturar el pool
## a baja velocidad.

class_name ArcadeSkidMarks
extends RefCounted

## Pool total de marcas vivas. 240 × 0,35 m ≈ 84 m de estela compartida.
const MAX_MARKS: int = 240
const MARK_SPACING: float = 0.35
const MARK_WIDTH: float = 0.16
const MARK_LENGTH: float = 0.30
## Separación sobre la superficie para evitar z-fighting.
const SURFACE_OFFSET: float = 0.02

const SURFACE_COLORS := {
	"asphalt": Color(0.13, 0.13, 0.14, 0.55),
	"wet_asphalt": Color(0.10, 0.11, 0.13, 0.45),
	"dirt": Color(0.34, 0.23, 0.14, 0.55),
	"gravel": Color(0.40, 0.37, 0.32, 0.50),
	"mud": Color(0.20, 0.14, 0.08, 0.65),
	"grass": Color(0.22, 0.28, 0.16, 0.45),
}

var multimesh_instance: MultiMeshInstance3D = null
## Últimos datos escritos (los getters de MultiMesh no son fiables en headless).
var last_transform: Transform3D = Transform3D()
var last_color: Color = Color.TRANSPARENT
var _mm: MultiMesh = null
var _next: int = 0
var _last_pos: Dictionary = {}

static func create(parent: Node3D):
	var marks = load("res://driving/backends/arcade_skid_marks.gd").new()
	marks._build(parent)
	return marks

func _build(parent: Node3D) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(MARK_WIDTH, MARK_LENGTH)
	mm.mesh = quad
	mm.instance_count = MAX_MARKS
	mm.visible_instance_count = 0

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SkidMarks"
	mmi.top_level = true
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

	multimesh_instance = mmi
	_mm = mm

## Suelta una marca si la rueda `wheel_key` se ha desplazado lo suficiente.
## Devuelve true si se añadió.
func drop(wheel_key: int, world_pos: Vector3, normal: Vector3, forward: Vector3, surface_type: String) -> bool:
	if _mm == null or multimesh_instance == null or not is_instance_valid(multimesh_instance):
		return false
	var last: Variant = _last_pos.get(wheel_key, null)
	if last is Vector3 and (last as Vector3).distance_to(world_pos) < MARK_SPACING:
		return false
	_last_pos[wheel_key] = world_pos

	var n: Vector3 = normal.normalized()
	if n.length_squared() < 0.5:
		n = Vector3.UP
	var f: Vector3 = forward - n * forward.dot(n)
	if f.length_squared() < 0.0001:
		f = Vector3(0.0, 0.0, -1.0) - n * (-n.z)
		if f.length_squared() < 0.0001:
			f = Vector3(1.0, 0.0, 0.0)
	f = f.normalized()
	var r: Vector3 = f.cross(n).normalized()

	var xf := Transform3D(Basis(r, f, n), world_pos + n * SURFACE_OFFSET)
	var idx: int = _next % MAX_MARKS
	_next += 1
	var col: Color = SURFACE_COLORS.get(surface_type, SURFACE_COLORS["dirt"])
	_mm.set_instance_transform(idx, xf)
	_mm.set_instance_color(idx, col)
	_mm.visible_instance_count = mini(_next, MAX_MARKS)
	last_transform = xf
	last_color = col
	return true

func get_visible_count() -> int:
	return _mm.visible_instance_count if _mm != null else 0

func clear() -> void:
	_next = 0
	_last_pos.clear()
	if _mm != null:
		_mm.visible_instance_count = 0