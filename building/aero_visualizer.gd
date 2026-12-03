## aero_visualizer.gd
## Visualizador 3D del Túnel de Viento Virtual y Estelas de Raycasts.
## Implementa la Sección 5 de docs/screwdriver-mvp-diseno.md.
##
## Representa físicamente en el espacio 3D cómo los raycasts de aire impactan
## y siguen la forma del vehículo antes de ser generado.

class_name AeroVisualizer
extends Node3D

var _mat_drag_high: StandardMaterial3D = null     ## Rojo: alto arrastre / choque frontal perpendicular
var _mat_drag_low: StandardMaterial3D = null      ## Verde: flujo laminar suave o desviado
var _mat_downforce: StandardMaterial3D = null     ## Púrpura/Magenta: carga vertical en alerones
var _mat_turbulent: StandardMaterial3D = null     ## Naranja/Ámbar: estela turbulenta / aire sucio desprendido
var _mat_free_flow: StandardMaterial3D = null     ## Cian translúcido: aire que no choca con el chasis

var _streamline_container: Node3D = null

func _ready() -> void:
	_init_materials()
	_streamline_container = Node3D.new()
	_streamline_container.name = "Streamlines"
	add_child(_streamline_container)

func _init_materials() -> void:
	_mat_drag_high = StandardMaterial3D.new()
	_mat_drag_high.albedo_color = Color(1.0, 0.2, 0.2, 0.9)
	_mat_drag_high.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_drag_high.render_priority = 5

	_mat_drag_low = StandardMaterial3D.new()
	_mat_drag_low.albedo_color = Color(0.2, 1.0, 0.4, 0.9)
	_mat_drag_low.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_drag_low.render_priority = 5

	_mat_downforce = StandardMaterial3D.new()
	_mat_downforce.albedo_color = Color(0.95, 0.2, 0.9, 0.95)
	_mat_downforce.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_downforce.render_priority = 6

	_mat_turbulent = StandardMaterial3D.new()
	_mat_turbulent.albedo_color = Color(1.0, 0.55, 0.05, 0.95)
	_mat_turbulent.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_turbulent.render_priority = 6

	_mat_free_flow = StandardMaterial3D.new()
	_mat_free_flow.albedo_color = Color(0.2, 0.75, 1.0, 0.30)
	_mat_free_flow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_free_flow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_free_flow.render_priority = 4

## Limpia todas las estelas y líneas 3D dibujadas
func clear_visuals() -> void:
	if is_instance_valid(_streamline_container):
		for c in _streamline_container.get_children():
			_streamline_container.remove_child(c)
			c.queue_free()

## Reconstruye las mallas 3D de estelas a partir de los datos del validador aerodinámico
func update_visuals(streamlines: Array[Dictionary]) -> void:
	clear_visuals()
	if not visible or streamlines.is_empty():
		return

	var high_lines: Array[Vector3] = []
	var low_lines: Array[Vector3] = []
	var down_lines: Array[Vector3] = []
	var turb_lines: Array[Vector3] = []
	var free_lines: Array[Vector3] = []

	for s in streamlines:
		var pts: Array = s.get("points", [])
		if pts.size() < 2:
			continue

		var is_hit: bool = s.get("is_hit", false)
		var is_turb: bool = s.get("is_turbulent", false)
		var cd: float = s.get("cd", 0.0)
		var down: float = s.get("downforce", 0.0)

		for i in range(pts.size() - 1):
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[i + 1]

			if not is_hit:
				free_lines.append(p0)
				free_lines.append(p1)
			elif is_turb:
				turb_lines.append(p0)
				turb_lines.append(p1)
			elif down > 0.0:
				down_lines.append(p0)
				down_lines.append(p1)
			elif cd >= 0.8:
				high_lines.append(p0)
				high_lines.append(p1)
			else:
				low_lines.append(p0)
				low_lines.append(p1)

	_create_line_mesh(high_lines, _mat_drag_high)
	_create_line_mesh(low_lines, _mat_drag_low)
	_create_line_mesh(down_lines, _mat_downforce)
	_create_line_mesh(turb_lines, _mat_turbulent)
	_create_line_mesh(free_lines, _mat_free_flow)

func _create_line_mesh(points: Array[Vector3], mat: Material) -> void:
	if points.is_empty():
		return
	var imm := ImmediateMesh.new()
	imm.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for p in points:
		imm.surface_add_vertex(p)
	imm.surface_end()

	var mi := MeshInstance3D.new()
	mi.mesh = imm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streamline_container.add_child(mi)
