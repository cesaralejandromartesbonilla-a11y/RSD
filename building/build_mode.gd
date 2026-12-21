## build_mode.gd
## Orquestador del taller de construcción 3D: cámara orbital, submodos, rotación R,
## colocación/borrado y sincronización con VehicleGraph.
## Delega materiales, ghost/raycast, herramientas, cableado, nodos e historial
## a módulos especializados bajo building/.

class_name BuildMode
extends Node3D

const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const PartData = preload("res://core/part_data.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const AerodynamicsValidator = preload("res://core/validators/aerodynamics_validator.gd")
const AeroVisualizerScript = preload("res://building/aero_visualizer.gd")
const MirrorSystemScript = preload("res://building/mirror_system.gd")
const RadialOrientationMenuScript = preload("res://ui/radial_orientation_menu.gd")
const ChainToolScript = preload("res://building/chain_tool.gd")
const HoseToolScript = preload("res://building/hose_tool.gd")
const PartConfigPanelScript = preload("res://ui/part_config_panel.gd")
const BuildMaterials = preload("res://building/build_materials.gd")
const BuildToolLogic = preload("res://building/build_tool_logic.gd")
const BuildWiringHelper = preload("res://building/build_wiring_helper.gd")
const BuildPartNodeFactory = preload("res://building/build_part_node_factory.gd")
const BuildGhostController = preload("res://building/build_ghost_controller.gd")
const BuildHistory = preload("res://building/build_history.gd")

const HOTBAR_PARTS: Array[int] = [9, 23, 21, 22, 83, 15, 26, 351, 360, 361]
const HORIZ_DIRS: Array[int] = [0, 1, 2, 3]
const ORBIT_SPEED: float = 0.4
const ZOOM_SPEED: float = 1.2
const ZOOM_MIN: float = 3.0
const ZOOM_MAX: float = 40.0
const CAT_COLORS: Dictionary = {
	0: Color(0.30, 0.55, 0.90), 1: Color(0.40, 0.80, 0.45),
	2: Color(0.90, 0.75, 0.15), 3: Color(0.95, 0.42, 0.12),
	4: Color(0.75, 0.30, 0.80), 255: Color(0.60, 0.60, 0.65),
}

enum EditSubMode { BUILD = 0, EXTENDER = 1, CHISEL = 2, WIRING = 3, CHAIN_TRACK = 4, CONFIGURE = 5 }

@export var cell_size: float = PartData.CELL_SIZE
@export var micro_cell_size: float = PartData.MICRO_CELL_SIZE
var grid_cell_size: float:
	get: return cell_size

var VehicleGraph: Node = null
var _aero_validator: AerodynamicsValidator = null
var _aero_visualizer: AeroVisualizer = null
var _chain_tool = ChainToolScript.new()
var _hose_tool = HoseToolScript.new()
var _history := BuildHistory.new()
var _config_panel: CanvasLayer = null
var _link_preview_root: Node3D = null
var _radial_menu: Node = null

var selected_part_type: int = -1
var selected_direction: int = 0
var selected_rotation: int = 0
var selected_axle_length: int = 3
var mirror_mode_active: bool = false
var hotbar_mode: int = 0
var current_submode: EditSubMode = EditSubMode.BUILD

var _mats: Dictionary = {}
var _mat_extender: StandardMaterial3D:
	get: return _mats.get("extender", null)
var _mat_chisel: StandardMaterial3D:
	get: return _mats.get("chisel", null)
var _ghost: Node3D = null
var _ghost_mesh: MeshInstance3D = null
var _mirror_ghost: Node3D = null
var _mirror_ghost_mesh: MeshInstance3D = null
var _mirror_plane_visual: MeshInstance3D = null
var _tool_ghost: Node3D = null
var _wiring_root: Node3D = null
var _wiring_preview_mesh: MeshInstance3D = null

var _ghost_grid_pos: Vector3i = Vector3i.ZERO
var _frozen_ghost_grid_pos: Vector3i = Vector3i.ZERO
var _ghost_direction: int = 0
var _ghost_valid: bool = false
var _hovered_config: PartConfig = null
var _preview_config: PartConfig = null
var _r_held: bool = false
var _r_press_time: float = 0.0
var _placed: Dictionary = {}

var _camera: Camera3D = null
var _orbit_pivot: Vector3 = Vector3.ZERO
var _orbit_yaw: float = 45.0
var _orbit_pitch: float = 35.0
var _orbit_distance: float = 12.0
var _orbit_dragging: bool = false

signal direction_changed(dir: int)
signal rotation_mode_changed(active: bool)
signal part_placed()
signal part_deleted()
signal powertrain_updated(summary: String, ratio: float)
signal hotbar_slot_selected(slot_idx: int, part_type: int)
signal submode_changed(mode: int, mode_name: String)
signal history_action(desc: String)
signal mirror_mode_changed(active: bool)
signal hotbar_mode_changed(mode: int)
signal open_catalog_requested()
signal checks_dialog_requested()
signal shortcuts_dialog_requested()

func _init() -> void:
	_init_vehicle_graph()

func _init_vehicle_graph() -> void:
	if VehicleGraph != null: return
	if Engine.has_singleton("VehicleGraph"):
		VehicleGraph = Engine.get_singleton("VehicleGraph"); return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and tree.root.has_node("VehicleGraph"):
		VehicleGraph = tree.root.get_node("VehicleGraph"); return
	VehicleGraph = VehicleGraphScript.new()

func _ready() -> void:
	_init_vehicle_graph()
	if get_viewport() != null: _camera = get_viewport().get_camera_3d()
	_mats = BuildMaterials.create_all()
	_create_ghosts()
	_setup_radial_menu()
	_wiring_root = Node3D.new(); _wiring_root.name = "WiringVisuals"; add_child(_wiring_root)
	_wiring_preview_mesh = MeshInstance3D.new(); _wiring_preview_mesh.name = "WiringPreview"
	_wiring_preview_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wiring_preview_mesh.visible = false; add_child(_wiring_preview_mesh)
	_aero_validator = AerodynamicsValidator.new()
	_aero_visualizer = AeroVisualizerScript.new(); _aero_visualizer.name = "AeroVisualizer"
	_aero_visualizer.visible = false; add_child(_aero_visualizer)
	_apply_camera()
	if VehicleGraph != null:
		VehicleGraph.part_added.connect(_on_part_added)
		VehicleGraph.part_removed.connect(_on_part_removed)
		push_undo_state()

func _build_ghost_mats() -> void:
	_mats = BuildMaterials.create_all()

func _create_ghost() -> void:
	_create_ghosts()

func _calculate_modified_config(cfg: PartConfig, is_extender: bool) -> PartConfig:
	return BuildToolLogic.calculate_modified_config(cfg, is_extender)

func _create_ghosts() -> void:
	_ghost = Node3D.new(); _ghost.name = "Ghost"
	_ghost_mesh = _make_ghost_mesh("GhostMesh"); _ghost.add_child(_ghost_mesh)
	_ghost.visible = false; add_child(_ghost)
	_mirror_ghost = Node3D.new(); _mirror_ghost.name = "MirrorGhost"
	_mirror_ghost_mesh = _make_ghost_mesh("MirrorGhostMesh"); _mirror_ghost.add_child(_mirror_ghost_mesh)
	_mirror_ghost.visible = false; add_child(_mirror_ghost)
	_mirror_plane_visual = MeshInstance3D.new(); _mirror_plane_visual.name = "MirrorPlaneVisual"
	var pm := QuadMesh.new(); pm.size = Vector2(24.0, 12.0); pm.orientation = PlaneMesh.FACE_X
	var pmat := StandardMaterial3D.new(); pmat.albedo_color = Color(0.2, 0.7, 1.0, 0.12)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mirror_plane_visual.mesh = pm; _mirror_plane_visual.material_override = pmat
	_mirror_plane_visual.position = Vector3(0.0, 5.0, 0.0); _mirror_plane_visual.visible = false
	add_child(_mirror_plane_visual)

func _make_ghost_mesh(mname: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = mname
	var bm := BoxMesh.new(); bm.size = Vector3.ONE * cell_size * 0.97
	mi.mesh = bm; mi.material_override = _mats["ok"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _setup_radial_menu() -> void:
	var canvas := CanvasLayer.new(); canvas.name = "RadialMenuCanvas"; canvas.layer = 15; add_child(canvas)
	_radial_menu = RadialOrientationMenuScript.new(); _radial_menu.name = "RadialOrientationMenu"
	_radial_menu.set_anchors_preset(Control.PRESET_FULL_RECT); canvas.add_child(_radial_menu)
	_radial_menu.referential_rotated.connect(func(_a: int, nd: int, nr: int):
		selected_direction = nd; selected_rotation = nr; direction_changed.emit(nd); _update_ghost())
	_radial_menu.preview_changed.connect(func(pd: int, pr: int):
		_ghost_direction = pd; selected_rotation = pr
		if is_instance_valid(_ghost): BuildGhostController.apply_orientation(_ghost, selected_part_type, pd, pr)
		if mirror_mode_active and is_instance_valid(_mirror_ghost):
			var tmp := PartConfig.make(selected_part_type, _ghost_grid_pos, pd, pr, selected_axle_length)
			if not MirrorSystemScript.is_centerline_piece(tmp):
				var mc := MirrorSystemScript.get_mirrored_config(tmp)
				if mc != null: BuildGhostController.apply_orientation(_mirror_ghost, selected_part_type, mc.direction, mc.rotation))
	_radial_menu.orientation_selected.connect(func(d: int): selected_direction = d; direction_changed.emit(d); _update_ghost())
	_radial_menu.roll_toggled.connect(func(): selected_rotation = (selected_rotation + 1) % 4; _update_ghost())
	_radial_menu.reset_orientation_requested.connect(func():
		selected_direction = 0; selected_rotation = 0; direction_changed.emit(0); _update_ghost())

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.keycode == KEY_R and not ke.echo:
			if ke.pressed and not _r_held: _enter_rotation_mode()
			elif not ke.pressed and _r_held: _exit_rotation_mode()
			return
		if ke.pressed and not ke.echo:
			if ke.alt_pressed or Input.is_key_pressed(KEY_ALT):
				if ke.keycode == KEY_Z: undo(); return
				if ke.keycode == KEY_Y: redo(); return
			match ke.keycode:
				KEY_T: cycle_submode(); return
				KEY_B: set_submode(EditSubMode.BUILD); return
				KEY_E: set_submode(EditSubMode.EXTENDER); return
				KEY_C: set_submode(EditSubMode.CHISEL); return
				KEY_K: set_submode(EditSubMode.WIRING); return
				KEY_V: toggle_wind_tunnel(); return
				KEY_M: toggle_mirror_mode(); return
				KEY_G: toggle_hotbar_mode(); return
				KEY_F: focus_camera_on_vehicle(); return
				KEY_X: checks_dialog_requested.emit(); return
				KEY_F1: shortcuts_dialog_requested.emit(); return
			if not _r_held and not ke.alt_pressed and not ke.ctrl_pressed:
				var slot_idx: int = (ke.keycode - KEY_1) if (ke.keycode >= KEY_1 and ke.keycode <= KEY_9) else (9 if ke.keycode == KEY_0 else -1)
				if slot_idx >= 0:
					if hotbar_mode == 1: _trigger_tool_hotbar_slot(slot_idx); return
					elif slot_idx < HOTBAR_PARTS.size():
						var pt: int = HOTBAR_PARTS[slot_idx]
						select_part_type(pt); hotbar_slot_selected.emit(slot_idx, pt); return
				if ke.keycode == KEY_Q: selected_rotation = (selected_rotation + 1) % 4; _update_ghost(); return
				if PartData.is_axle(selected_part_type):
					if ke.keycode == KEY_BRACKETLEFT: set_axle_length(selected_axle_length - 1); return
					if ke.keycode == KEY_BRACKETRIGHT: set_axle_length(selected_axle_length + 1); return
	if _r_held: return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE: _orbit_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if mb.shift_pressed and PartData.is_axle(selected_part_type): set_axle_length(selected_axle_length + 1)
			else: _orbit_distance = clampf(_orbit_distance / ZOOM_SPEED, ZOOM_MIN, ZOOM_MAX); _apply_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if mb.shift_pressed and PartData.is_axle(selected_part_type): set_axle_length(selected_axle_length - 1)
			else: _orbit_distance = clampf(_orbit_distance * ZOOM_SPEED, ZOOM_MIN, ZOOM_MAX); _apply_camera()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed: _handle_mouse_action(true, mb.shift_pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed: _handle_mouse_action(false, mb.shift_pressed)
	elif event is InputEventMouseMotion and _orbit_dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * ORBIT_SPEED
		_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * ORBIT_SPEED, 5.0, 85.0)
		_apply_camera()

func _handle_mouse_action(is_left: bool, is_shift: bool) -> void:
	match current_submode:
		EditSubMode.WIRING:
			BuildWiringHelper.apply_wiring_action(VehicleGraph, _get_hovered_part(), is_left, is_shift, _hose_tool,
				push_undo_state, _refresh_wiring_visuals, _refresh_link_preview, func(m: String): history_action.emit(m))
		EditSubMode.CHAIN_TRACK: _apply_chain_track_action(is_left)
		EditSubMode.CONFIGURE:
			if is_left: _apply_configure_action()
		EditSubMode.EXTENDER, EditSubMode.CHISEL:
			_apply_tool_action((current_submode == EditSubMode.EXTENDER) if is_left else (current_submode != EditSubMode.EXTENDER))
		_:
			if is_left and _ghost_valid and selected_part_type >= 0: _place_part()
			elif not is_left: _delete_at_cursor()

func _enter_rotation_mode() -> void:
	_r_held = true; _r_press_time = Time.get_ticks_msec() / 1000.0; _frozen_ghost_grid_pos = _ghost_grid_pos
	if _radial_menu != null:
		var vp := get_viewport()
		var pos := Vector2(640, 360)
		if _camera != null and is_instance_valid(_ghost) and _ghost.visible and not _camera.is_position_behind(_ghost.global_position):
			pos = _camera.unproject_position(_ghost.global_position)
		elif vp != null: pos = vp.get_mouse_position()
		if vp != null: pos = pos.clamp(Vector2(210, 210), vp.get_visible_rect().size - Vector2(210, 210))
		_radial_menu.open_menu(pos, selected_direction, selected_rotation)
	if _ghost_mesh: _ghost_mesh.material_override = _mats["rot"]
	rotation_mode_changed.emit(true)

func _exit_rotation_mode() -> void:
	var dt := (Time.get_ticks_msec() / 1000.0) - _r_press_time
	_r_held = false; var changed := false
	if _radial_menu != null and _radial_menu.is_menu_open():
		var res: Variant = _radial_menu.close_menu()
		if res is Vector2i and (res.x != selected_direction or res.y != selected_rotation):
			selected_direction = res.x; selected_rotation = res.y; changed = true
		elif res is int and res != selected_direction:
			selected_direction = res; changed = true
	if not changed and dt < 0.22: selected_rotation = (selected_rotation + 1) % 4
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _ghost_mesh: _ghost_mesh.material_override = _mats["ok"] if _ghost_valid else _mats["bad"]
	rotation_mode_changed.emit(false); direction_changed.emit(selected_direction); _update_ghost()

func _process(delta: float) -> void:
	if _camera == null:
		_camera = get_viewport().get_camera_3d()
		if _camera == null: return
	_process_camera_navigation(delta)
	if is_instance_valid(_ghost): _ghost.visible = false
	if is_instance_valid(_mirror_ghost): _mirror_ghost.visible = false
	if is_instance_valid(_tool_ghost): _tool_ghost.visible = false
	if is_instance_valid(_wiring_preview_mesh): _wiring_preview_mesh.visible = false
	match current_submode:
		EditSubMode.BUILD: _update_ghost()
		EditSubMode.WIRING: BuildWiringHelper.update_preview(_wiring_preview_mesh, VehicleGraph, _get_hovered_part(), micro_cell_size, _mats["wire_preview"])
		EditSubMode.EXTENDER, EditSubMode.CHISEL: _update_tool_ghost()

func _process_camera_navigation(delta: float) -> void:
	if _r_held: return
	var mv := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
	)
	if mv.length_squared() > 0.001:
		mv = mv.normalized(); var yr := deg_to_rad(_orbit_yaw)
		var spd: float = 24.0 if Input.is_key_pressed(KEY_SHIFT) else 12.0
		_orbit_pivot += (Vector3(-sin(yr), 0.0, -cos(yr)) * mv.y + Vector3(cos(yr), 0.0, -sin(yr)) * mv.x) * spd * delta
		_apply_camera()

func _apply_camera() -> void:
	if _camera == null: return
	var yr := deg_to_rad(_orbit_yaw); var pr := deg_to_rad(_orbit_pitch)
	_camera.position = _orbit_pivot + Vector3(_orbit_distance * cos(pr) * sin(yr), _orbit_distance * sin(pr), _orbit_distance * cos(pr) * cos(yr))
	_camera.look_at(_orbit_pivot + Vector3(0, 0.5, 0), Vector3.UP)

func _update_ghost() -> void:
	if selected_part_type < 0: return
	var gp: Vector3i = _frozen_ghost_grid_pos if _r_held else Vector3i.ZERO
	var eff_dir: int = _ghost_direction if _r_held else selected_direction
	if not _r_held:
		var res := BuildGhostController.resolve_placement(self, _camera, VehicleGraph, selected_part_type, selected_direction, cell_size, micro_cell_size)
		if not res.get("visible", false): return
		gp = res["grid_pos"]; eff_dir = res["dir"]
	_ghost_direction = eff_dir; _ghost_grid_pos = gp
	_ghost.position = Vector3(gp) * micro_cell_size
	BuildGhostController.apply_orientation(_ghost, selected_part_type, _ghost_direction, selected_rotation)
	_ghost.visible = true
	var tmp := PartConfig.make(selected_part_type, gp, _ghost_direction, selected_rotation, selected_axle_length)
	_ghost_valid = VehicleGraph.can_place_part(tmp) and VehicleGraph.is_part_connected_to_graph(tmp)
	if not _r_held and _ghost_mesh: _ghost_mesh.material_override = _mats["ok"] if _ghost_valid else _mats["bad"]
	BuildGhostController.update_mirror_ghost(_mirror_ghost, _mirror_ghost_mesh, tmp, VehicleGraph, _ghost_valid, mirror_mode_active, selected_part_type, micro_cell_size, _mats["ok"], _mats["bad"])

func _place_part() -> void:
	push_undo_state()
	var cfg := PartConfig.make(selected_part_type, _ghost_grid_pos, _ghost_direction, selected_rotation, selected_axle_length)
	VehicleGraph.add_part(cfg)
	if mirror_mode_active and not MirrorSystemScript.is_centerline_piece(cfg):
		var mc := MirrorSystemScript.get_mirrored_config(cfg)
		if mc != null and VehicleGraph.can_place_part(mc): VehicleGraph.add_part(mc)
	part_placed.emit(); recalculate_powertrain()

func _delete_at_cursor() -> void:
	var cfg := _get_hovered_part()
	if cfg == null: return
	push_undo_state()
	VehicleGraph.remove_part(cfg, false)
	if mirror_mode_active and not MirrorSystemScript.is_centerline_piece(cfg):
		var mc := MirrorSystemScript.get_mirrored_config(cfg)
		if mc != null:
			for v in mc.get_occupied_voxels():
				var p: PartConfig = VehicleGraph.get_part_at_voxel(v)
				if p != null and p != cfg: VehicleGraph.remove_part(p, false); break
	part_deleted.emit(); recalculate_powertrain()

func _update_tool_ghost() -> void:
	_hovered_config = _get_hovered_part()
	var is_ext := (current_submode == EditSubMode.EXTENDER)
	var mod_cfg := BuildToolLogic.calculate_modified_config(_hovered_config, is_ext)
	if mod_cfg == null: _preview_config = null; return
	if _preview_config == null or not _preview_config.equals(mod_cfg) or not is_instance_valid(_tool_ghost):
		_preview_config = mod_cfg
		if is_instance_valid(_tool_ghost): _tool_ghost.queue_free()
		_tool_ghost = PartMeshFactory.create_visual_node(mod_cfg, cell_size); add_child(_tool_ghost)
	_tool_ghost.position = Vector3(mod_cfg.position) * micro_cell_size
	BuildToolLogic.apply_tool_material_recursive(_tool_ghost, (_mats["extender"] if is_ext else _mats["chisel"]) if VehicleGraph.can_place_part(mod_cfg, _hovered_config) else _mats["bad"])
	_tool_ghost.visible = true

func _apply_tool_action(is_extender: bool) -> void:
	if _hovered_config == null: return
	var modified := BuildToolLogic.calculate_modified_config(_hovered_config, is_extender)
	if modified == null: return
	if not VehicleGraph.can_place_part(modified, _hovered_config):
		history_action.emit("⚠️ Sin espacio para modificar " + PartData.get_part_name(_hovered_config.part_type)); return
	push_undo_state()
	var orig := _hovered_config
	var desc := "%s: %s -> %s" % ["Extendido" if is_extender else "Cincelado", PartData.get_part_name(orig.part_type), PartData.get_part_name(modified.part_type)]
	if VehicleGraph.replace_part(orig, modified):
		_hovered_config = modified
		if mirror_mode_active and not MirrorSystemScript.is_centerline_piece(orig):
			var mo := MirrorSystemScript.get_mirrored_config(orig)
			if mo != null:
				for v in mo.get_occupied_voxels():
					var p: PartConfig = VehicleGraph.get_part_at_voxel(v)
					if p != null and p != orig and p != modified:
						var mm := BuildToolLogic.calculate_modified_config(p, is_extender)
						if mm != null and VehicleGraph.can_place_part(mm, p): VehicleGraph.replace_part(p, mm)
						break
		recalculate_powertrain(); history_action.emit(desc)
		if is_instance_valid(_tool_ghost): _tool_ghost.queue_free(); _tool_ghost = null

func _get_hovered_part() -> PartConfig:
	var res := BuildGhostController.raycast_under_mouse(self, _camera)
	var col: Variant = res.get("collider")
	return (col as Object).get_meta("part_config") if (col != null and (col as Object).has_meta("part_config")) else null

func push_undo_state() -> void: _history.push_state(VehicleGraph)
func undo() -> void:
	if not _history.undo(VehicleGraph, clear_all_visuals): history_action.emit("⚠️ Nada que deshacer"); return
	focus_camera_on_vehicle(); recalculate_powertrain()
	if current_submode == EditSubMode.WIRING: _refresh_wiring_visuals()
	history_action.emit("↩️ Deshacer (Alt+Z)")
func redo() -> void:
	if not _history.redo(VehicleGraph, clear_all_visuals): history_action.emit("⚠️ Nada que rehacer"); return
	focus_camera_on_vehicle(); recalculate_powertrain()
	if current_submode == EditSubMode.WIRING: _refresh_wiring_visuals()
	history_action.emit("↪️ Rehacer (Alt+Y)")

func _refresh_wiring_visuals() -> void: BuildWiringHelper.refresh_visuals(_wiring_root, _wiring_preview_mesh, VehicleGraph, cell_size, micro_cell_size, _mats)
func _clear_wiring_visuals() -> void: BuildWiringHelper.clear_visuals(_wiring_root, _wiring_preview_mesh)

func toggle_mirror_mode() -> bool: set_mirror_mode(not mirror_mode_active); return mirror_mode_active
func cycle_direction() -> void: selected_direction = (selected_direction + 1) % 6; _update_ghost(); direction_changed.emit(selected_direction)
func set_mirror_mode(active: bool) -> void:
	mirror_mode_active = active
	if is_instance_valid(_mirror_plane_visual): _mirror_plane_visual.visible = active
	if not active and is_instance_valid(_mirror_ghost): _mirror_ghost.visible = false
	mirror_mode_changed.emit(active)
	history_action.emit("🪞 Modo Espejo: " + ("ACTIVADO [M]" if active else "DESACTIVADO [M]"))

func toggle_hotbar_mode() -> int: set_hotbar_mode(1 if hotbar_mode == 0 else 0); return hotbar_mode
func set_hotbar_mode(mode: int) -> void:
	hotbar_mode = clampi(mode, 0, 1); hotbar_mode_changed.emit(hotbar_mode)
	history_action.emit("Barra: " + ("🛠️ Herramientas de Edición" if hotbar_mode == 1 else "📦 Piezas Rápidas"))

func _trigger_tool_hotbar_slot(slot_idx: int) -> void:
	match slot_idx:
		0: set_submode(EditSubMode.BUILD)
		1: set_submode(EditSubMode.EXTENDER)
		2: set_submode(EditSubMode.CHISEL)
		3: set_submode(EditSubMode.WIRING)
		4: toggle_mirror_mode()
		5: toggle_wind_tunnel()
		6: focus_camera_on_vehicle()
		7: set_submode(EditSubMode.CHAIN_TRACK)
		8: set_submode(EditSubMode.CONFIGURE)

func set_submode(mode: EditSubMode) -> void:
	current_submode = mode
	if is_instance_valid(_tool_ghost): _tool_ghost.visible = false
	if is_instance_valid(_ghost): _ghost.visible = (mode == EditSubMode.BUILD and selected_part_type >= 0)
	var names := ["Construir", "Extensor", "Cincel", "Cablear", "Cadena / Oruga", "Configurar Bloque"]
	if mode == EditSubMode.WIRING: _refresh_wiring_visuals()
	else: _clear_wiring_visuals()
	if mode != EditSubMode.CHAIN_TRACK: _chain_tool.reset()
	if mode != EditSubMode.CONFIGURE and _config_panel != null and is_instance_valid(_config_panel): _config_panel.call("close")
	submode_changed.emit(int(mode), names[int(mode)]); history_action.emit("Modo: " + names[int(mode)])

func cycle_submode() -> void: set_submode(((int(current_submode) + 1) % 4) as EditSubMode)

func _apply_configure_action() -> void:
	var h := _get_hovered_part()
	if h == null: return
	if _config_panel == null or not is_instance_valid(_config_panel):
		_config_panel = PartConfigPanelScript.new(); add_child(_config_panel)
	_config_panel.call("open_for_part", VehicleGraph, h)

func _apply_chain_track_action(is_add: bool) -> void:
	var h := _get_hovered_part()
	if h == null: _chain_tool.reset(); return
	if not is_add:
		_chain_tool.reset(); _hose_tool.reset()
		if VehicleGraph != null and VehicleGraph.has_method("remove_chain_links_at"):
			VehicleGraph.call("remove_chain_links_at", h.position)
			history_action.emit("⛓️ Enlaces de cadena/oruga/manguera eliminados"); _refresh_link_preview()
		return
	var res: Dictionary = _chain_tool.handle_part_click(VehicleGraph, h) if (PartData.is_gear(h.part_type) or PartData.is_wheel(h.part_type) or _chain_tool.has_pending) else _hose_tool.handle_part_click(VehicleGraph, h)
	history_action.emit(str(res.get("message", ""))); _refresh_link_preview()

func _refresh_link_preview() -> void:
	if _link_preview_root == null or not is_instance_valid(_link_preview_root):
		_link_preview_root = Node3D.new(); _link_preview_root.name = "ChainTrackPreviewRoot"; add_child(_link_preview_root)
	ChainToolScript.rebuild_preview_visuals(_link_preview_root, VehicleGraph, micro_cell_size)
	HoseToolScript.rebuild_hose_previews(_link_preview_root, VehicleGraph, micro_cell_size)

func recalculate_powertrain() -> PowertrainSolver.PowertrainResult:
	var wheels: Array[PartConfig] = []; var typed: Array[PartConfig] = []
	for c: Variant in VehicleGraph.get_all_configs():
		var cfg := c as PartConfig; typed.append(cfg)
		if PartData.is_wheel(cfg.part_type): wheels.append(cfg)
	var res := PowertrainSolver.solve(typed, wheels)
	powertrain_updated.emit(res.powertrain_summary, res.total_ratio)
	return res

func select_part_type(part_type: int) -> void:
	selected_part_type = part_type
	if PartData.is_axle(part_type): selected_axle_length = PartData.get_axle_length(part_type)
	var c: Color = CAT_COLORS.get(PartData.get_props(part_type).category, CAT_COLORS[255])
	_mats["ok"].albedo_color = Color(c.r, c.g, c.b, 0.42)
	if _ghost_mesh != null:
		var gi: Dictionary = PartMeshFactory.get_part_ghost_mesh_and_scale(part_type, cell_size, selected_axle_length)
		for m in [_ghost_mesh, _mirror_ghost_mesh]:
			if m != null:
				m.mesh = gi.get("mesh", null); m.scale = gi.get("scale", Vector3.ONE)
				m.rotation_degrees = gi.get("rotation_degrees", Vector3.ZERO); m.position = gi.get("offset", Vector3.ZERO)

func set_axle_length(new_len: int) -> void:
	selected_axle_length = clampi(new_len, 1, PartData.MAX_EXTENDED_LENGTH)
	if _ghost_mesh != null and PartData.is_axle(selected_part_type):
		var gi: Dictionary = PartMeshFactory.get_part_ghost_mesh_and_scale(selected_part_type, cell_size, selected_axle_length)
		_ghost_mesh.mesh = gi.get("mesh", null)
		if _mirror_ghost_mesh != null: _mirror_ghost_mesh.mesh = gi.get("mesh", null)
		_update_ghost()

func get_selected_direction() -> int: return selected_direction
func set_workshop_origin(world_pos: Vector3, yaw_deg: float = 0.0) -> void:
	position = world_pos; rotation_degrees.y = yaw_deg; focus_camera_on_vehicle()

func focus_camera_on_vehicle() -> void:
	var configs: Array = VehicleGraph.get_all_configs()
	var center := Vector3.ZERO
	if not configs.is_empty():
		for c: Variant in configs: center += Vector3((c as PartConfig).position)
		center = (center / float(configs.size())) * micro_cell_size
	_orbit_pivot = to_global(center) if is_inside_tree() else (position + center)
	_apply_camera()

func _on_part_added(config: PartConfig) -> void:
	var node := BuildPartNodeFactory.create_placed_part_node(config, cell_size, micro_cell_size)
	add_child(node); _placed[config.compute_hash()] = node
	if _aero_visualizer != null and _aero_visualizer.visible and _aero_validator != null:
		_aero_validator.recalculate_from_change_point(VehicleGraph, [config])
		_aero_visualizer.update_visuals(_aero_validator.streamlines)

func _on_part_removed(config: PartConfig) -> void:
	var key: int = config.compute_hash()
	if _placed.has(key):
		var n := _placed[key] as Node
		if is_instance_valid(n): n.queue_free()
		_placed.erase(key)
	if _aero_visualizer != null and _aero_visualizer.visible and _aero_validator != null:
		_aero_validator.recalculate_from_change_point(VehicleGraph, [config])
		_aero_visualizer.update_visuals(_aero_validator.streamlines)

func clear_all_visuals() -> void:
	if _aero_visualizer != null: _aero_visualizer.clear_visuals()
	for key in _placed:
		if is_instance_valid(_placed[key]): (_placed[key] as Node).queue_free()
	_placed.clear()

func toggle_wind_tunnel() -> bool:
	if _aero_visualizer == null or _aero_validator == null or VehicleGraph == null: return false
	var is_act := not _aero_visualizer.visible; _aero_visualizer.visible = is_act
	if is_act: _aero_validator.validate(VehicleGraph); _aero_visualizer.update_visuals(_aero_validator.streamlines); history_action.emit("🌬️ " + _aero_validator.message)
	else: _aero_visualizer.clear_visuals(); history_action.emit("🌬️ Túnel de Viento Desactivado")
	return is_act

func rebuild_from_graph() -> void:
	clear_all_visuals()
	for c: Variant in VehicleGraph.get_all_configs(): _on_part_added(c as PartConfig)
	focus_camera_on_vehicle(); recalculate_powertrain()
