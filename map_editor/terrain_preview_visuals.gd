#==============================================================================
# Archivo: res://map_editor/terrain_preview_visuals.gd
# Descripción: Renderizador de previsualizaciones 3D en tiempo real para las
#              herramientas del Editor de Terreno (Pincel, Road Tool, Vetas).
#==============================================================================
class_name TerrainPreviewVisuals
extends Node3D

const InertialRoadGeneratorScript = preload("res://map_editor/inertial_road_generator.gd")
const MineralVeinScript = preload("res://map_editor/mineral_vein_builder.gd")

var _sculpt_cursor: Node3D = null
var _sculpt_ring: MeshInstance3D = null
var _sculpt_arrow: MeshInstance3D = null
var _sculpt_mat: StandardMaterial3D = null

var _mineral_ghost: Node3D = null
var _mineral_ghost_mat: StandardMaterial3D = null
var _last_ghost_ore: StringName = &""

var _road_markers_root: Node3D = null
var _road_preview_mi: MeshInstance3D = null
var _road_preview_imm: ImmediateMesh = null
var _road_preview_mat: StandardMaterial3D = null
var _last_waypoints: Array[Vector3] = []
var _last_marker_sig: String = ""

func _ready() -> void:
	_build_sculpt_cursor()
	_build_road_preview()
	_build_mineral_ghost(&"iron_ore")
	hide_all()

func _build_sculpt_cursor() -> void:
	_sculpt_cursor = Node3D.new()
	_sculpt_cursor.name = "SculptBrushPreview"
	add_child(_sculpt_cursor)

	_sculpt_mat = StandardMaterial3D.new()
	_sculpt_mat.albedo_color = Color(0.20, 0.90, 0.55, 0.45)
	_sculpt_mat.emission_enabled = true
	_sculpt_mat.emission = Color(0.20, 0.90, 0.55)
	_sculpt_mat.emission_energy_multiplier = 0.8
	_sculpt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sculpt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sculpt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Anillo exterior del pincel (Cylinder hueco / disco fino)
	_sculpt_ring = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.25
	cyl.radial_segments = 32
	_sculpt_ring.mesh = cyl
	_sculpt_ring.material_override = _sculpt_mat
	_sculpt_cursor.add_child(_sculpt_ring)

	# Indicador vertical de dirección (elevar/hundir)
	_sculpt_arrow = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.45
	cone.height = 1.4
	_sculpt_arrow.mesh = cone
	_sculpt_arrow.position = Vector3(0.0, 1.2, 0.0)
	_sculpt_arrow.material_override = _sculpt_mat
	_sculpt_cursor.add_child(_sculpt_arrow)

func _build_road_preview() -> void:
	_road_markers_root = Node3D.new()
	_road_markers_root.name = "RoadNodeMarkers"
	add_child(_road_markers_root)

	_road_preview_imm = ImmediateMesh.new()
	_road_preview_mi = MeshInstance3D.new()
	_road_preview_mi.name = "RoadSplinePreview"
	_road_preview_mi.mesh = _road_preview_imm

	_road_preview_mat = StandardMaterial3D.new()
	_road_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_road_preview_mat.vertex_color_use_as_albedo = true
	_road_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_road_preview_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_road_preview_mi.material_override = _road_preview_mat
	add_child(_road_preview_mi)

func _build_mineral_ghost(ore_id: StringName) -> void:
	if _mineral_ghost != null and is_instance_valid(_mineral_ghost):
		if _mineral_ghost.get_parent():
			_mineral_ghost.get_parent().remove_child(_mineral_ghost)
		_mineral_ghost.queue_free()

	_last_ghost_ore = ore_id
	_mineral_ghost_mat = StandardMaterial3D.new()
	_mineral_ghost_mat.albedo_color = Color(0.25, 0.95, 0.55, 0.50)
	_mineral_ghost_mat.emission_enabled = true
	_mineral_ghost_mat.emission = Color(0.25, 0.95, 0.55)
	_mineral_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mineral_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var temp := MineralVeinScript.create_vein_node(ore_id, Vector3.ZERO, 101)
	var mesh_node := temp.get_node_or_null("VeinMesh") as MeshInstance3D
	_mineral_ghost = Node3D.new()
	_mineral_ghost.name = "MineralGhostPreview"
	if mesh_node:
		var ghost_mi := MeshInstance3D.new()
		ghost_mi.mesh = mesh_node.mesh
		ghost_mi.material_override = _mineral_ghost_mat
		_mineral_ghost.add_child(ghost_mi)
	temp.free()
	add_child(_mineral_ghost)

func hide_all() -> void:
	if _sculpt_cursor: _sculpt_cursor.visible = false
	if _mineral_ghost: _mineral_ghost.visible = false
	if _road_preview_mi: _road_preview_mi.visible = false
	if _road_markers_root: _road_markers_root.visible = false

## Actualiza el cursor 3D del Pincel de Escultura.
func update_sculpt_preview(hit_pos: Vector3, radius: float, is_lowering: bool) -> void:
	hide_all()
	if _sculpt_cursor == null:
		return
	_sculpt_cursor.visible = true
	_sculpt_arrow.visible = true
	_sculpt_cursor.position = hit_pos + Vector3(0.0, 0.12, 0.0)
	_sculpt_ring.scale = Vector3(radius, 1.0, radius)

	if is_lowering:
		var col := Color(0.95, 0.40, 0.20, 0.50)
		_sculpt_mat.albedo_color = col
		_sculpt_mat.emission = Color(0.95, 0.35, 0.15)
		_sculpt_arrow.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	else:
		var col := Color(0.20, 0.90, 0.55, 0.45)
		_sculpt_mat.albedo_color = col
		_sculpt_mat.emission = Color(0.20, 0.90, 0.55)
		_sculpt_arrow.rotation_degrees = Vector3.ZERO

## Actualiza el cursor 3D del Pincel de Pintura de Bioma.
func update_biome_preview(hit_pos: Vector3, radius: float, color: Color) -> void:
	hide_all()
	if _sculpt_cursor == null:
		return
	_sculpt_cursor.visible = true
	_sculpt_arrow.visible = false
	_sculpt_cursor.position = hit_pos + Vector3(0.0, 0.12, 0.0)
	_sculpt_ring.scale = Vector3(radius, 1.0, radius)
	_sculpt_mat.albedo_color = Color(color.r, color.g, color.b, 0.55)
	_sculpt_mat.emission = color

## Actualiza el fantasma 3D de la veta mineral en la posición del cursor.
func update_mineral_preview(hit_pos: Vector3, ore_id: StringName, is_valid: bool) -> void:
	hide_all()
	if ore_id != _last_ghost_ore or _mineral_ghost == null:
		_build_mineral_ghost(ore_id)
	_mineral_ghost.visible = true
	_mineral_ghost.position = hit_pos

	if is_valid:
		_mineral_ghost_mat.albedo_color = Color(0.30, 0.95, 0.55, 0.55)
		_mineral_ghost_mat.emission = Color(0.20, 0.85, 0.45)
	else:
		_mineral_ghost_mat.albedo_color = Color(0.95, 0.20, 0.20, 0.55)
		_mineral_ghost_mat.emission = Color(0.95, 0.15, 0.15)

## Actualiza los marcadores de nodos viales y la previsualización de trayectoria curva hacia el cursor.
func update_road_preview(
	waypoints: Array[Vector3],
	hover_pos: Vector3,
	has_hover: bool,
	all_nodes: Array[Dictionary] = [],
	selected_node: Dictionary = {},
	drag_road_wps: Array[Vector3] = [],
	drag_road_closed: bool = false,
	multi_selected: Array[Dictionary] = [],
	edit_mode: bool = false
) -> Dictionary:
	hide_all()
	if _road_markers_root: _road_markers_root.visible = true
	_sync_road_markers(waypoints, all_nodes, selected_node, multi_selected, edit_mode)
	var status := {"min_radius": INF, "hairpins": 0, "preview_len": 0.0}

	if _road_preview_imm == null:
		return status
	_road_preview_imm.clear_surfaces()

	var preview_wps: Array[Vector3] = []
	var preview_closed: bool = false
	if drag_road_wps.size() >= 2:
		preview_wps = drag_road_wps.duplicate()
		preview_closed = drag_road_closed
	else:
		if not has_hover or waypoints.is_empty() or selected_node.get("found", false):
			return status
		preview_wps = waypoints.duplicate()
		if (hover_pos - preview_wps[-1]).length() < 3.0:
			return status
		preview_wps.append(hover_pos)

	var res = InertialRoadGeneratorScript.generate_road(preview_wps, preview_closed)
	if not res.success or res.curve == null:
		return status

	status["min_radius"] = res.min_detected_radius
	status["hairpins"] = res.hairpins_decomposed
	status["preview_len"] = res.total_length

	var curve: Curve3D = res.curve
	_road_preview_mi.visible = true
	var is_tight: bool = (res.hairpins_decomposed > 0 or res.min_detected_radius < 24.5)
	var ribbon_col := Color(1.0, 0.72, 0.15, 0.65) if is_tight else Color(0.15, 0.85, 1.0, 0.65)

	_road_preview_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var total_len: float = curve.get_baked_length()
	var steps := maxi(2, int(ceil(total_len / 2.5)))
	for i in range(steps + 1):
		var d := minf(float(i) * (total_len / float(steps)), total_len)
		var t: Transform3D = curve.sample_baked_with_rotation(d, true, true)
		var right: Vector3 = t.basis.y.cross(-t.basis.z).normalized()
		var center: Vector3 = t.origin + Vector3(0.0, 0.35, 0.0)
		_road_preview_imm.surface_set_color(ribbon_col)
		_road_preview_imm.surface_add_vertex(center - right * 2.8)
		_road_preview_imm.surface_set_color(ribbon_col)
		_road_preview_imm.surface_add_vertex(center + right * 2.8)
	_road_preview_imm.surface_end()

	return status

func _sync_road_markers(
	waypoints: Array[Vector3],
	all_nodes: Array[Dictionary] = [],
	selected_node: Dictionary = {},
	multi_selected: Array[Dictionary] = [],
	edit_mode: bool = false
) -> void:
	if _road_markers_root == null:
		return
	var nodes_to_draw: Array[Dictionary] = all_nodes
	if nodes_to_draw.is_empty():
		for i in range(waypoints.size()):
			nodes_to_draw.append({ "road_idx": -1, "node_idx": i, "pos": waypoints[i] })
	var sel_r: int = int(selected_node.get("road_idx", -99)) if selected_node.get("found", false) else -99
	var sel_n: int = int(selected_node.get("node_idx", -99)) if selected_node.get("found", false) else -99
	var multi_keys: Dictionary = {}
	for ms in multi_selected:
		multi_keys["%d:%d" % [int(ms["road_idx"]), int(ms["node_idx"])]] = true
	var sig := "%d:%d:%d:%s:%s:%s" % [nodes_to_draw.size(), sel_r, sel_n, str(multi_keys.keys()), str(edit_mode), str(nodes_to_draw)]
	if sig == _last_marker_sig:
		return
	_last_marker_sig = sig
	for child in _road_markers_root.get_children():
		child.queue_free()
	var base_rad: float = 2.10 if edit_mode else 0.70
	var sel_rad: float = 2.55 if edit_mode else 0.90
	for idx in range(nodes_to_draw.size()):
		var nd: Dictionary = nodes_to_draw[idx]
		var r_idx: int = int(nd.get("road_idx", -1))
		var n_idx: int = int(nd.get("node_idx", 0))
		var is_sel: bool = (r_idx == sel_r and n_idx == sel_n) or multi_keys.has("%d:%d" % [r_idx, n_idx])
		var mi := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = sel_rad if is_sel else base_rad
		sph.height = sph.radius * 2.0
		mi.mesh = sph
		var pos_v := Vector3(nd["pos"])
		mi.position = pos_v + Vector3(0.0, 0.85, 0.0)
		var mat := StandardMaterial3D.new()
		if is_sel:
			mat.albedo_color = Color(1.0, 0.78, 0.15)
		elif r_idx == -1:
			mat.albedo_color = Color(0.25, 1.0, 0.45) if n_idx == waypoints.size() - 1 else Color(0.15, 0.85, 1.0)
		else:
			mat.albedo_color = Color(0.45, 0.72, 0.95)
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = edit_mode
		mi.material_override = mat
		_road_markers_root.add_child(mi)
