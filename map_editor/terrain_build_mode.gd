## terrain_build_mode.gd
## Controlador independiente del Modo Construcción de Terreno y Carreteras (RSD - Etapa 7).
## Desacoplado 100% de BuildMode. Orquesta MapEditorCamera, raycast 3D, vistas previas,
## herramientas interactivas (Pincel, Road Tool, Vetas, Generador) y persistencia .rsdmap.

class_name TerrainBuildMode
extends Node3D

signal tool_changed(tool_idx: int)
signal mode_exit_requested()
signal world_state_changed(has_terrain: bool, has_roads: bool)

const HudTerrainBuildScript = preload("res://map_editor/hud_terrain_build.gd")
const WorldChunkManagerScript = preload("res://map_editor/world_chunk_manager.gd")
const TerrainPreviewScript = preload("res://map_editor/terrain_preview_visuals.gd")
const RoadNetworkToolScript = preload("res://map_editor/road_network_tool.gd")
const MineralVeinScript = preload("res://map_editor/mineral_vein_builder.gd")
const MapEditorCameraScript = preload("res://map_editor/map_editor_camera.gd")
const VoxelTerrainManagerScript = preload("res://map_editor/voxel_terrain_manager.gd")
const StructureBuilderScript = preload("res://map_editor/structure_builder_tool.gd")
const MapDialogScript = preload("res://map_editor/map_dialog.gd")
const TerrainUndoRedoScript = preload("res://map_editor/terrain_undo_redo.gd")
const BiomeSplatMapScript = preload("res://map_editor/biome_splat_map.gd")
const SurfaceMaterialDetectorScript = preload("res://driving/surface_material_detector.gd")
const RoadNodeEditorScript = preload("res://map_editor/road_node_editor.gd")
const RaceGateBuilderScript = preload("res://map_editor/race_gate_builder.gd")
const RaceTimerHudScript = preload("res://driving/race_timer_hud.gd")
const TerrainTactileQueueScript = preload("res://map_editor/terrain_tactile_queue.gd")
const WaterToolScript = preload("res://map_editor/water_tool.gd")

enum TerrainTool { SCULPT = 0, ROAD = 1, MINERALS = 2, GENERATE = 3, BIOME = 4, WATER = 5 }
const ORE_DISPLAY_NAMES := { &"iron_ore": "Hierro", &"copper_ore": "Cobre", &"coal": "Carbón" }

@export var is_active: bool = false
var current_tool: int = TerrainTool.ROAD

var _hud = null
var _world_root: Node3D = null
var _chunk_manager = null
var _voxel_manager = null
var _road_network = null
var _structure_tool = null
var _map_dialog = null
var _undo_redo = TerrainUndoRedoScript.new()
var _active_sculpt_dabs: Array[Dictionary] = []
var _biome_splat = BiomeSplatMapScript.new()
var _active_biome_dabs: Array[Dictionary] = []
var _selected_biome_idx: int = 0
var _smooth_strength: float = 0.35
var tactile_delay_enabled: bool = true
var _tactile := TerrainTactileQueueScript.new()
var _tactile_queue: Array[Dictionary]:
	get: return _tactile.queue
const TACTILE_BASE_DELAY_MS: int = 420
const TACTILE_STEP_DELAY_MS: int = 95
var _previews = null
var _cam_ctrl = null
var _reference_grid: Node3D = null

var use_voxel_terrain: bool = false
var is_structure_mode: bool = false
var _structure_preset: int = 0
var _structure_yaw: float = 0.0
var _structure_demolish: bool = false
var _structure_snap: bool = true
var _voxel_brush_mode: int = 0
var _flatten_target_y: float = 0.0
var _brush_radius: float = 8.0
var _brush_strength: float = 2.2
var _sculpt_lowering: bool = false
var _selected_ore_idx: int = 0
var _is_sculpt_dragging: bool = false
var _last_sculpt_pos: Vector3 = Vector3.INF
var _last_sculpt_msec: int = 0
var _is_resizing_radius: bool = false
var _radius_pivot_screen: Vector2 = Vector2.ZERO
var _radius_pivot_world: Vector3 = Vector3.ZERO
var _radius_start_val: float = 8.0
var _last_hover_valid: bool = false
var _last_hover_pos: Vector3 = Vector3.ZERO
var _last_hover_collider: Object = null
var _hovered_road_node: Dictionary = {}
var _dragging_road_node: Dictionary = {}
var _drag_road_before_snap: Dictionary = {}
var _drag_road_moved: bool = false
var _last_road_drag_msec: int = 0
var _road_editor = RoadNodeEditorScript.new()
var _drag_road_base_positions: Dictionary = {}
var _drag_road_start_world: Vector3 = Vector3.ZERO
var _water_tool = WaterToolScript.new()

func _ready() -> void:
	if _cam_ctrl == null: _cam_ctrl = MapEditorCameraScript.new()
	_setup_world_root()
	_setup_hud()
	_setup_reference_grid()
	_setup_previews()
	deactivate()

func setup(cam: Camera3D, external_world_container: Node3D = null) -> void:
	if _cam_ctrl == null: _cam_ctrl = MapEditorCameraScript.new()
	_cam_ctrl.camera = cam
	if external_world_container != null:
		if _chunk_manager != null and _chunk_manager.get_parent() != external_world_container:
			if _chunk_manager.get_parent(): _chunk_manager.get_parent().remove_child(_chunk_manager)
			external_world_container.add_child(_chunk_manager)
		if _voxel_manager != null and _voxel_manager.get_parent() != external_world_container:
			if _voxel_manager.get_parent(): _voxel_manager.get_parent().remove_child(_voxel_manager)
			external_world_container.add_child(_voxel_manager)
		_world_root = external_world_container
		_rebuild_roads_and_embankments()

func _setup_world_root() -> void:
	if _world_root == null:
		_world_root = Node3D.new(); _world_root.name = "TerrainWorldRoot"; add_child(_world_root)
	if _chunk_manager == null:
		_chunk_manager = WorldChunkManagerScript.new(); _chunk_manager.name = "WorldChunkManager"; _world_root.add_child(_chunk_manager)
	if _voxel_manager == null:
		_voxel_manager = VoxelTerrainManagerScript.new(); _voxel_manager.name = "VoxelTerrainManager"; _world_root.add_child(_voxel_manager)
	if _road_network == null:
		_road_network = RoadNetworkToolScript.new()

func _setup_hud() -> void:
	_hud = HudTerrainBuildScript.new(); _hud.name = "HudTerrainBuild"; add_child(_hud)
	_hud.tool_selected.connect(_on_tool_selected)
	_hud.generate_requested.connect(_on_generate_requested)
	_hud.save_map_requested.connect(open_save_dialog)
	_hud.load_map_requested.connect(open_load_dialog)
	_hud.sculpt_mode_toggled.connect(func(): _sculpt_lowering = not _sculpt_lowering; _sync_preview())
	_hud.brush_radius_changed.connect(func(d: float): _brush_radius = clampf(_brush_radius + d, 2.0, 24.0); _sync_preview())
	_hud.voxel_brush_selected.connect(func(m: int): _voxel_brush_mode = m; _sync_preview())
	_hud.voxel_mode_toggled.connect(func(): set_voxel_mode_enabled(not use_voxel_terrain))
	_hud.structure_mode_toggled.connect(func(): set_structure_mode_enabled(not is_structure_mode))
	_hud.structure_preset_selected.connect(func(idx: int): _structure_preset = idx; _structure_demolish = false; _sync_preview())
	_hud.structure_rotate_requested.connect(func(): _structure_yaw = fmod(_structure_yaw + 45.0, 360.0); _sync_preview())
	_hud.structure_demolish_toggled.connect(func(): _structure_demolish = not _structure_demolish; _sync_preview())
	_hud.structure_snap_toggled.connect(func(): _structure_snap = not _structure_snap; _sync_preview())
	_hud.structure_undo_requested.connect(func(): if _structure_tool: _structure_tool.undo_last(); _emit_world_changed())
	_hud.structure_clear_requested.connect(func(): if _structure_tool: _structure_tool.clear_all(); _emit_world_changed())
	_hud.ore_type_cycled.connect(func(): _selected_ore_idx = (_selected_ore_idx + 1) % MineralVeinScript.ORE_TYPES.size(); _sync_preview())
	_hud.road_finish_requested.connect(_finish_road_segment)
	_hud.road_undo_requested.connect(_undo_road_node)
	_hud.road_clear_requested.connect(_clear_all_roads)
	_hud.road_v3_toggled.connect(func():
		if _road_network:
			_road_network.set_use_v3_road(not _road_network.use_v3_road)
			_hud.set_road_v3_state(_road_network.use_v3_road)
			if _road_network.current_waypoints.size() >= 2:
				_rebuild_roads_and_embankments()
	)
	_hud.road_v3_cfg_changed.connect(func(key: String, val: Variant):
		if _road_network:
			_road_network.v3_cfg[key] = val
			if key == "shoulder_width":
				_road_network.current_shoulder_width = float(val)
			_rebuild_roads_and_embankments()
	)
	_hud.road_preset_selected.connect(func(preset_idx: int):
		if _road_network:
			_road_network.set_active_preset(preset_idx)
			_hud.set_road_preset_state(_road_network.active_preset)
			_hud.set_road_cfg_value("shoulder_width", _road_network.current_shoulder_width)
			if _road_network.current_waypoints.size() >= 2:
				_rebuild_roads_and_embankments()
	)
	_hud.road_ramp_mode_cycled.connect(func():
		if _road_network:
			_road_network.set_active_ramp_mode((_road_network.active_ramp_mode + 1) % 3)
			_hud.set_road_ramp_mode_state(_road_network.active_ramp_mode)
			if _road_network.current_waypoints.size() >= 2:
				_rebuild_roads_and_embankments()
	)
	_hud.road_gates_toggled.connect(func():
		if _road_network:
			_road_network.set_auto_race_gates(not _road_network.auto_race_gates)
			_hud.set_road_gates_state(_road_network.auto_race_gates)
			if _road_network.current_waypoints.size() >= 2:
				_rebuild_roads_and_embankments()
	)
	_hud.clear_terrain_requested.connect(_clear_all_world)
	_hud.biome_type_selected.connect(func(b_idx: int): _selected_biome_idx = b_idx; _sync_preview())
	_hud.smooth_strength_changed.connect(func(val: float): _smooth_strength = clampf(val, 0.10, 1.0))
	_hud.tactile_delay_toggled.connect(func(): set_tactile_delay_enabled(not tactile_delay_enabled))
	_hud.road_edit_mode_toggled.connect(func():
		_road_editor.edit_mode_active = not _road_editor.edit_mode_active
		if not _road_editor.edit_mode_active:
			_road_editor.clear_selection()
		_sync_road_edit_hud()
		_refresh_hover_preview()
	)
	_hud.road_edit_snap_toggled.connect(func(): _road_editor.grid_snap_enabled = not _road_editor.grid_snap_enabled; _sync_road_edit_hud())
	_hud.road_edit_copy_requested.connect(func(): _road_editor_copy())
	_hud.road_edit_paste_requested.connect(func(): _road_editor_paste())
	_bind_biome_splat()

func _bind_biome_splat() -> void:
	SurfaceMaterialDetectorScript.set_biome_splat_map(_biome_splat)
	if _voxel_manager:
		_biome_splat.apply_to_material(_voxel_manager.get_material())
	if _chunk_manager:
		_biome_splat.apply_to_material(_chunk_manager.get_terrain_material())

func _setup_reference_grid() -> void:
	if _reference_grid != null: return
	_reference_grid = Node3D.new(); _reference_grid.name = "TerrainReferenceGrid"; add_child(_reference_grid)
	var mi := MeshInstance3D.new(); var pm := PlaneMesh.new()
	pm.size = Vector2(256.0, 256.0); pm.subdivide_width = 16; pm.subdivide_depth = 16
	mi.mesh = pm; mi.position = Vector3(0.0, -0.04, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.22, 0.18, 0.28); mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat; _reference_grid.add_child(mi)

func _setup_previews() -> void:
	_previews = TerrainPreviewScript.new(); _previews.name = "TerrainPreviewVisuals"; add_child(_previews)
	if _structure_tool == null:
		_structure_tool = StructureBuilderScript.new(); _structure_tool.name = "StructureBuilderTool"; add_child(_structure_tool)
	if _map_dialog == null:
		_map_dialog = MapDialogScript.new(); _map_dialog.name = "MapDialog"; _map_dialog.set_terrain_mode_node(self); add_child(_map_dialog)

func open_save_dialog() -> void:
	if _map_dialog: _map_dialog.open_save()

func open_load_dialog() -> void:
	if _map_dialog: _map_dialog.open_load()

func activate() -> void:
	is_active = true; visible = true; process_mode = Node.PROCESS_MODE_INHERIT
	if use_voxel_terrain and _voxel_manager: _voxel_manager.unbake_static_terrain()
	if _hud: _hud.visible = true
	if _reference_grid: _reference_grid.visible = not has_generated_terrain()
	if _cam_ctrl: _cam_ctrl.apply(self)
	_sync_preview()
	if is_inside_tree() and get_viewport():
		_update_raycast_hover(get_viewport().get_mouse_position())

func toggle_shortcuts_panel() -> void:
	if _hud and _hud.has_method("toggle_shortcuts_panel"):
		_hud.toggle_shortcuts_panel()

func deactivate() -> void:
	flush_tactile_queue()
	is_active = false; _is_sculpt_dragging = false; _is_resizing_radius = false; visible = false; process_mode = Node.PROCESS_MODE_DISABLED
	if _hud: _hud.visible = false
	if _reference_grid: _reference_grid.visible = false
	if _previews: _previews.hide_all()
	if _structure_tool: _structure_tool.hide_preview()

func set_structure_mode_enabled(enabled: bool) -> void:
	is_structure_mode = enabled
	_is_sculpt_dragging = false
	_is_resizing_radius = false
	_sync_preview()

func bake_voxel_for_drive(center: Vector3 = Vector3.ZERO) -> void:
	if use_voxel_terrain and _voxel_manager and _voxel_manager.has_terrain():
		_voxel_manager.clear_viewer_anchor()
		_voxel_manager.bake_to_static_terrain(center)

func set_voxel_mode_enabled(enabled: bool) -> void:
	use_voxel_terrain = enabled and VoxelTerrainManagerScript.is_voxel_addon_available()
	if use_voxel_terrain and _chunk_manager:
		_chunk_manager.clear_all_chunks()
	elif not use_voxel_terrain and _voxel_manager:
		_voxel_manager.clear_world()
	_emit_world_changed()
	_sync_preview()

func has_generated_terrain() -> bool:
	if use_voxel_terrain:
		return _voxel_manager != null and _voxel_manager.has_terrain()
	return _chunk_manager != null and _chunk_manager.get_loaded_chunk_count() > 0

func has_generated_world() -> bool:
	var has_structs: bool = _structure_tool != null and _structure_tool.get_structure_count() > 0
	return has_generated_terrain() or has_structs or (_road_network != null and _road_network.has_any_road())

func get_spawn_height_at(wx: float, wz: float) -> float:
	if use_voxel_terrain and _voxel_manager and _voxel_manager.has_terrain():
		return _voxel_manager.get_height_at(wx, wz)
	if has_generated_terrain():
		var h: float = _chunk_manager.get_height_at(wx, wz)
		return h + 0.25 if _chunk_manager.is_on_road_footprint(wx, wz) else h
	return 0.25 if (_road_network != null and _road_network.has_any_road()) else 0.0

func _emit_world_changed() -> void:
	var has_t := has_generated_terrain()
	if _reference_grid and is_active: _reference_grid.visible = not has_t
	world_state_changed.emit(has_t, _road_network.has_any_road() if _road_network else false)

func _on_tool_selected(tool_idx: int) -> void:
	current_tool = tool_idx; _is_sculpt_dragging = false; tool_changed.emit(tool_idx)
	if is_inside_tree() and get_viewport(): _update_raycast_hover(get_viewport().get_mouse_position())
	else: _refresh_hover_preview()
	if _hud:
		_hud.set_info_text("Herramienta: %s — %s" % [HudTerrainBuildScript.TOOLS[tool_idx]["name"], HudTerrainBuildScript.TOOLS[tool_idx]["desc"]])

func _on_generate_requested() -> void:
	_undo_redo.clear(); _active_biome_dabs.clear()
	_biome_splat.clear()
	if use_voxel_terrain and _voxel_manager != null:
		_voxel_manager.generate_world(randi() % 99999, 16.0)
		_emit_world_changed()
		if _hud:
			_hud.set_info_text("🧱 Terreno Voxel SDF generado (Transvoxel LOD) | Seed: %d" % _voxel_manager.world_seed)
		return
	if _chunk_manager == null: return
	_chunk_manager.height_amplitude = 14.0
	_chunk_manager.set_seed(randi() % 99999)
	_chunk_manager.update_streaming(_cam_ctrl.target if _cam_ctrl else Vector3.ZERO, 2)
	_rebuild_roads_and_embankments()
	_emit_world_changed()
	if _hud:
		_hud.set_info_text("🎲 Mundo generado: %d chunks (320x320m) | %d vetas | Seed: %d" % [
			_chunk_manager.get_loaded_chunk_count(), _chunk_manager.get_all_mineral_veins().size(), _chunk_manager.world_seed
		])

func _clear_all_world() -> void:
	_clear_tactile_queue()
	_undo_redo.clear(); _active_sculpt_dabs.clear(); _active_biome_dabs.clear()
	_biome_splat.clear()
	if _chunk_manager: _chunk_manager.clear_all_chunks()
	if _voxel_manager: _voxel_manager.clear_world()
	if _road_network: _road_network.clear_all()
	if _structure_tool: _structure_tool.clear_all()
	_emit_world_changed(); _refresh_hover_preview()
	if _hud: _hud.set_info_text("🧹 Terreno y carreteras limpiados")

func undo() -> bool:
	var lbl: String = _undo_redo.undo()
	if lbl != "":
		_emit_world_changed(); _refresh_hover_preview()
		return true
	return false

func redo() -> bool:
	var lbl: String = _undo_redo.redo()
	if lbl != "":
		_emit_world_changed(); _refresh_hover_preview()
		return true
	return false

func get_undo_redo():
	return _undo_redo

func _finish_road_segment() -> void:
	if _road_network == null: return
	var before: Dictionary = _road_network.capture_snapshot()
	if _road_network.finish_current_road():
		var after: Dictionary = _road_network.capture_snapshot()
		_undo_redo.push_action("Finalizar vía", func():
			_road_network.restore_snapshot(before); _rebuild_roads_and_embankments()
		, func():
			_road_network.restore_snapshot(after); _rebuild_roads_and_embankments()
		)
		_rebuild_roads_and_embankments(); _refresh_hover_preview()
		if _hud: _hud.set_info_text("✅ Tramo consolidado. Haz clic para trazar una nueva vía o intersección.")

func _undo_road_node() -> void:
	if _road_network and _road_network.undo_last_waypoint():
		_rebuild_roads_and_embankments(); _emit_world_changed(); _refresh_hover_preview()

func _clear_all_roads() -> void:
	if _road_network:
		_road_network.clear_all(); _rebuild_roads_and_embankments(); _emit_world_changed(); _refresh_hover_preview()

func _sync_preview() -> void:
	if _hud and _hud.has_method("update_preview_state"):
		var ore_id := MineralVeinScript.ORE_TYPES[_selected_ore_idx]
		_hud.update_preview_state(_sculpt_lowering, _brush_radius, ORE_DISPLAY_NAMES.get(ore_id, "Mena"))
		if _hud.has_method("set_voxel_brush_state"):
			_hud.set_voxel_brush_state(use_voxel_terrain, _voxel_brush_mode)
		if _hud.has_method("set_structure_hud_state"):
			_hud.set_structure_hud_state(is_structure_mode, _structure_preset, _structure_yaw, _structure_demolish, _structure_snap)
		if _hud.has_method("set_biome_state"):
			_hud.set_biome_state(_selected_biome_idx)
	_refresh_hover_preview()

func _unhandled_input(event: InputEvent) -> void:
	if not is_active: return
	if _map_dialog and _map_dialog.visible: return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.keycode == KEY_Z:
			if ke.shift_pressed: redo()
			else: undo()
			get_viewport().set_input_as_handled(); return
		elif ke.ctrl_pressed and ke.keycode == KEY_Y:
			redo()
			get_viewport().set_input_as_handled(); return
		if ke.keycode == KEY_G:
			set_structure_mode_enabled(not is_structure_mode)
			get_viewport().set_input_as_handled(); return
		if is_structure_mode:
			if ke.keycode == KEY_TAB:
				if _hud and _hud.has_method("toggle_structure_catalog"):
					_hud.toggle_structure_catalog()
				get_viewport().set_input_as_handled(); return
			elif ke.keycode >= KEY_1 and ke.keycode <= KEY_9:
				_structure_preset = ke.keycode - KEY_1; _structure_demolish = false; _sync_preview()
				get_viewport().set_input_as_handled(); return
			elif ke.keycode == KEY_R:
				_structure_yaw = fmod(_structure_yaw + 45.0, 360.0); _sync_preview()
				get_viewport().set_input_as_handled(); return
			elif ke.keycode == KEY_X:
				_structure_demolish = not _structure_demolish; _sync_preview()
				get_viewport().set_input_as_handled(); return
			elif ke.keycode == KEY_BACKSPACE or (ke.keycode == KEY_Z and ke.ctrl_pressed):
				if _structure_tool: _structure_tool.undo_last(); _emit_world_changed()
				get_viewport().set_input_as_handled(); return
			elif ke.keycode == KEY_L:
				if _structure_tool:
					var msg: String = _structure_tool.link_gate_node(_last_hover_collider)
					if msg != "":
						print("[RaceGateLink] %s" % msg)
						_emit_world_changed()
				get_viewport().set_input_as_handled(); return
		if ke.keycode >= KEY_1 and ke.keycode <= KEY_6:
			if _hud: _hud.select_tool(ke.keycode - KEY_1)
			get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_TAB:
			if current_tool == TerrainTool.MINERALS: _selected_ore_idx = (_selected_ore_idx + 1) % MineralVeinScript.ORE_TYPES.size()
			elif current_tool == TerrainTool.BIOME: _selected_biome_idx = (_selected_biome_idx + 1) % BiomeSplatMapScript.BIOME_LABELS.size()
			elif current_tool == TerrainTool.ROAD and _road_network:
				_road_network.set_active_preset((_road_network.active_preset + 1) % 3)
				if _hud and _hud.has_method("set_road_preset_state"):
					_hud.set_road_preset_state(_road_network.active_preset)
					_hud.set_road_cfg_value("shoulder_width", _road_network.current_shoulder_width)
				if _road_network.current_waypoints.size() >= 2:
					_rebuild_roads_and_embankments()
			elif current_tool == TerrainTool.SCULPT:
				if use_voxel_terrain: _voxel_brush_mode = (_voxel_brush_mode + 1) % 4
				else: _sculpt_lowering = not _sculpt_lowering
			_sync_preview(); get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_R and (current_tool == TerrainTool.SCULPT or current_tool == TerrainTool.BIOME) and not is_structure_mode:
			_is_resizing_radius = true
			_is_sculpt_dragging = false
			_radius_pivot_screen = get_viewport().get_mouse_position() if get_viewport() else Vector2.ZERO
			_radius_pivot_world = _last_hover_pos
			_radius_start_val = _brush_radius
			get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_BRACKETLEFT:
			_brush_radius = clampf(_brush_radius - 2.0, 2.0, 24.0); _sync_preview(); get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_BRACKETRIGHT:
			_brush_radius = clampf(_brush_radius + 2.0, 2.0, 24.0); _sync_preview(); get_viewport().set_input_as_handled(); return
		elif (ke.keycode == KEY_BACKSPACE or (ke.keycode == KEY_Z and ke.ctrl_pressed)) and current_tool == TerrainTool.ROAD:
			_undo_road_node(); get_viewport().set_input_as_handled(); return
		elif current_tool == TerrainTool.ROAD and _road_editor.edit_mode_active and not is_structure_mode:
			if ke.ctrl_pressed and ke.keycode == KEY_A:
				_road_editor.select_all_nodes(_road_network); _refresh_hover_preview(); get_viewport().set_input_as_handled(); return
			elif ke.ctrl_pressed and ke.keycode == KEY_C:
				_road_editor_copy(); get_viewport().set_input_as_handled(); return
			elif ke.ctrl_pressed and ke.keycode == KEY_V:
				_road_editor_paste(); get_viewport().set_input_as_handled(); return
			elif ke.keycode == KEY_ESCAPE:
				_road_editor.clear_selection(); _refresh_hover_preview(); get_viewport().set_input_as_handled(); return
			elif ke.keycode == KEY_S:
				_road_editor.grid_snap_enabled = not _road_editor.grid_snap_enabled; _sync_road_edit_hud(); get_viewport().set_input_as_handled(); return
			elif (ke.keycode == KEY_X or ke.keycode == KEY_DELETE) and not _road_editor.selected_nodes.is_empty():
				_road_editor_delete(ke.shift_pressed); get_viewport().set_input_as_handled(); return
			elif (ke.keycode == KEY_E or ke.keycode == KEY_Q) and not _road_editor.selected_nodes.is_empty():
				_road_editor_elevate(1.0 if ke.keycode == KEY_E else -1.0); get_viewport().set_input_as_handled(); return
		elif (ke.keycode == KEY_X or ke.keycode == KEY_DELETE) and current_tool == TerrainTool.ROAD and not _road_editor.edit_mode_active and _hovered_road_node.get("found", false):
			_delete_hovered_road_node(ke.shift_pressed); get_viewport().set_input_as_handled(); return
		elif (ke.keycode == KEY_E or ke.keycode == KEY_Q) and current_tool == TerrainTool.ROAD and not _road_editor.edit_mode_active and _hovered_road_node.get("found", false):
			_elevate_hovered_road_node(1.0 if ke.keycode == KEY_E else -1.0)
			get_viewport().set_input_as_handled(); return
		elif (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER) and current_tool == TerrainTool.ROAD:
			_finish_road_segment(); get_viewport().set_input_as_handled(); return
	elif event is InputEventKey and not event.pressed and (event as InputEventKey).keycode == KEY_R:
		if _is_resizing_radius:
			_is_resizing_radius = false
			if get_viewport(): _update_raycast_hover(get_viewport().get_mouse_position())
			get_viewport().set_input_as_handled(); return

	if _is_resizing_radius and event is InputEventMouseMotion:
		var mpos := (event as InputEventMouseMotion).position
		_brush_radius = clampf(_radius_start_val + (mpos.x - _radius_pivot_screen.x) * 0.08, 2.0, 24.0)
		_last_hover_pos = _radius_pivot_world
		_sync_preview()
		get_viewport().set_input_as_handled(); return

	if current_tool == TerrainTool.ROAD and not is_structure_mode and event is InputEventMouseButton:
		var wmb := event as InputEventMouseButton
		if wmb.pressed and wmb.shift_pressed and (wmb.button_index == MOUSE_BUTTON_WHEEL_UP or wmb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if _road_editor.edit_mode_active and not _road_editor.selected_nodes.is_empty():
				_road_editor_elevate(1.0 if wmb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
				get_viewport().set_input_as_handled(); return
			elif _hovered_road_node.get("found", false):
				_elevate_hovered_road_node(1.0 if wmb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
				get_viewport().set_input_as_handled(); return

	# ── Herramienta Agua (WATER) ──────────────────────────────────────────
	# Se atiende ANTES que la cámara, pero SÓLO se consume el evento cuando la
	# herramienta hace algo. Así, con el cursor fuera de todo volumen, el
	# scroll sigue haciendo zoom y el clic derecho sigue orbitando.
	# ── Herramienta Agua (WATER): [M] alterna Área/Rellenar hueco, [B] paredes ──
	if current_tool == TerrainTool.WATER and not is_structure_mode and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_M:
				_water_tool.toggle_mode()
				_sync_water_info(null)
				get_viewport().set_input_as_handled()
				return
			elif ke.keycode == KEY_B:
				_water_tool.toggle_area_walls()
				var target_w = _water_tool.find_nearest(_world_root, _last_hover_pos) if _last_hover_valid else null
				if target_w != null and target_w.mode == 0:
					target_w.show_walls = _water_tool.area_walls_enabled
					var fp_w: Vector2 = target_w.get_footprint()
					var d_w: float = maxf(target_w.get_bounds().size.y, WaterToolScript.MIN_DEPTH)
					target_w.configure_box(target_w.get_center_xz(), Vector3(fp_w.x, d_w, fp_w.y))
				_sync_water_info(target_w)
				get_viewport().set_input_as_handled()
				return
			elif ke.keycode == KEY_C or ke.keycode == KEY_V or ke.keycode == KEY_O:
				# Agua F2/F3: [C] corriente, [V] viscosidad, [O] oleaje. Sólo se
				# consume si hay un volumen bajo el cursor; si no, la tecla sigue
				# su curso.
				var target_p = _water_tool.find_nearest(_world_root, _last_hover_pos) if _last_hover_valid else null
				if target_p != null and target_p.profile != null:
					if ke.keycode == KEY_C:
						var before_cur: Vector3 = target_p.profile.current_velocity
						_water_tool.cycle_current(target_p)
						_push_water_current_undo(target_p, before_cur)
					elif ke.keycode == KEY_V:
						var before_drag := Vector2(target_p.profile.drag_linear, target_p.profile.drag_quadratic)
						_water_tool.cycle_drag(target_p)
						_push_water_drag_undo(target_p, before_drag)
					else:
						var before_waves: bool = target_p.profile.waves_enabled
						_water_tool.toggle_waves(target_p)
						_push_water_waves_undo(target_p, before_waves)
					_sync_water_info(target_p)
					get_viewport().set_input_as_handled()
					return
	if current_tool == TerrainTool.WATER and not is_structure_mode and event is InputEventMouseButton:
		if _handle_water_mouse(event as InputEventMouseButton):
			get_viewport().set_input_as_handled()
			return


	if _cam_ctrl and _cam_ctrl.handle_mouse_input(event, get_viewport()): return
	if event is InputEventMouseMotion:
		_update_raycast_hover((event as InputEventMouseMotion).position)
		if _road_editor.is_box_selecting:
			_road_editor.box_end_screen = (event as InputEventMouseMotion).position
			if _hud and _hud.has_method("set_road_box_select"):
				var r := Rect2(_road_editor.box_start_screen, _road_editor.box_end_screen - _road_editor.box_start_screen).abs()
				_hud.set_road_box_select(true, r)
			get_viewport().set_input_as_handled()
			return
		if _dragging_road_node.get("found", false) and current_tool == TerrainTool.ROAD and _last_hover_valid:
			if _road_editor.edit_mode_active and not _road_editor.selected_nodes.is_empty():
				_road_editor.move_selected_by(_road_network, _last_hover_pos - _drag_road_start_world, _drag_road_base_positions)
			else:
				_road_network.move_node(_dragging_road_node["road_idx"], _dragging_road_node["node_idx"], _last_hover_pos)
			_dragging_road_node["pos"] = _last_hover_pos
			_hovered_road_node = _dragging_road_node
			_drag_road_moved = true
			_refresh_hover_preview()
		elif current_tool == TerrainTool.ROAD and not is_structure_mode and _last_hover_valid and _road_network:
			_hovered_road_node = _road_network.find_nearest_node(_last_hover_pos, 5.5)
			_refresh_hover_preview()
		if _is_sculpt_dragging and (current_tool == TerrainTool.SCULPT or current_tool == TerrainTool.BIOME) and _last_hover_valid:
			var now_ms := Time.get_ticks_msec()
			if _last_sculpt_pos == Vector3.INF or _last_hover_pos.distance_to(_last_sculpt_pos) >= 1.2 or (now_ms - _last_sculpt_msec) >= 120:
				_last_sculpt_pos = _last_hover_pos
				_last_sculpt_msec = now_ms
				if current_tool == TerrainTool.BIOME:
					_paint_biome_at(_last_hover_pos)
				else:
					_apply_sculpt_at(_last_hover_pos, Input.is_key_pressed(KEY_SHIFT) != _sculpt_lowering)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_update_raycast_hover(mb.position)
				if _last_hover_valid:
					if current_tool == TerrainTool.ROAD and not is_structure_mode and _road_network:
						var ginfo: Dictionary = RaceGateBuilderScript.extract_gate_info(_last_hover_collider)
						if ginfo.get("found", false) and _hud and _hud.has_method("show_gate_telemetry"):
							var recs: Array = RaceTimerHudScript.get_saved_records_for_track(str(ginfo.get("track_id", "")))
							_hud.show_gate_telemetry(ginfo, recs)
							get_viewport().set_input_as_handled()
							return
						var near: Dictionary = _road_network.find_nearest_node(_last_hover_pos, 5.5)
						if _road_editor.edit_mode_active:
							if near.get("found", false):
								var r_i := int(near["road_idx"]); var n_i := int(near["node_idx"])
								if mb.shift_pressed:
									_road_editor.toggle_selection(r_i, n_i)
								elif not _road_editor.is_selected(r_i, n_i):
									_road_editor.select_single(r_i, n_i)
								_dragging_road_node = near
								_hovered_road_node = near
								_drag_road_start_world = _last_hover_pos
								_drag_road_base_positions = _road_editor.capture_selected_positions(_road_network)
								_drag_road_before_snap = _road_network.capture_snapshot()
								_drag_road_moved = false
								_refresh_hover_preview()
							else:
								_road_editor.is_box_selecting = true
								_road_editor.box_start_screen = mb.position
								_road_editor.box_end_screen = mb.position
							get_viewport().set_input_as_handled()
							return
						var is_loop_close: bool = near.get("found", false) and int(near.get("road_idx", -2)) == -1 and int(near.get("node_idx", -1)) == 0 and _road_network.current_waypoints.size() >= 3 and not _road_network.current_closed
						if near.get("found", false) and not is_loop_close:
							_dragging_road_node = near
							_hovered_road_node = near
							_drag_road_before_snap = _road_network.capture_snapshot()
							_drag_road_moved = false
							_last_road_drag_msec = Time.get_ticks_msec()
							_refresh_hover_preview()
							get_viewport().set_input_as_handled()
							return
					if (current_tool == TerrainTool.SCULPT or current_tool == TerrainTool.BIOME) and not is_structure_mode:
						_is_sculpt_dragging = true
						_active_sculpt_dabs.clear()
						_active_biome_dabs.clear()
					_handle_left_click(_last_hover_pos)
					get_viewport().set_input_as_handled()
			else:
				if _road_editor.is_box_selecting:
					_road_editor.is_box_selecting = false
					if _hud and _hud.has_method("set_road_box_select"):
						_hud.set_road_box_select(false)
					var r := Rect2(_road_editor.box_start_screen, _road_editor.box_end_screen - _road_editor.box_start_screen).abs()
					if r.size.x > 6.0 and r.size.y > 6.0:
						var cam: Camera3D = _cam_ctrl.camera if _cam_ctrl else null
						_road_editor.select_in_screen_rect(cam, _road_network, r, mb.shift_pressed)
					elif not mb.shift_pressed:
						_road_editor.clear_selection()
					_refresh_hover_preview()
				_is_sculpt_dragging = false
				if _tactile_queue.is_empty():
					_commit_voxel_sculpt_stroke()
					_commit_biome_stroke()
				_commit_road_node_drag()

## Gestiona los botones de ratón de la herramienta Agua.
## Devuelve true si consumió el evento (la cámara no debe procesarlo).
## Controles: Scroll = escalar huella; Alt+Scroll = mover level_y;
## Clic derecho = borrar el volumen más cercano.
func _handle_water_mouse(mb: InputEventMouseButton) -> bool:
	if _world_root == null:
		return false
	var is_up: bool = mb.button_index == MOUSE_BUTTON_WHEEL_UP
	var is_down: bool = mb.button_index == MOUSE_BUTTON_WHEEL_DOWN
	if (is_up or is_down) and _last_hover_valid:
		var dir: float = 1.0 if is_up else -1.0
		var target = _water_tool.find_nearest(_world_root, _last_hover_pos)
		if mb.alt_pressed:
			# Alt+Scroll: mover la lámina del volumen bajo el cursor.
			if target == null:
				return false
			var before_level: float = target.profile.level_y
			_water_tool.adjust_level(target, dir)
			_push_water_edit_undo("Nivel de agua", target, before_level)
			_sync_water_info(target)
			return true
		# Scroll: escalar la huella (del volumen bajo el cursor o del default).
		var before_fp: float = _water_tool.pending_footprint
		var target_fp: float = target.get_footprint().x if target != null else 0.0
		_water_tool.scale_volume(target, dir)
		if target != null:
			_push_water_size_undo("Escalar agua", target, target_fp)
		_sync_water_info(target)
		return true
	if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		# Sólo se consume si de verdad había un volumen que borrar; si no, el
		# evento cae en la cámara y el usuario puede orbitar normalmente.
		if _water_tool.remove_nearest(_world_root, _last_hover_pos):
			_emit_world_changed(); _refresh_hover_preview()
			if _hud: _hud.set_info_text("🌊 Volumen de agua eliminado")
			return true
	return false

## Undo de un cambio de tamaño de un volumen concreto.
func _push_water_size_undo(label: String, vol, before_footprint: float) -> void:
	if vol == null:
		return
	_undo_redo.push_action(label, func():
		var d: float = maxf(vol.get_bounds().size.y, WaterToolScript.MIN_DEPTH)
		vol.configure_box(vol.get_center_xz(), Vector3(before_footprint, d, before_footprint))
	, func():
		var d: float = maxf(vol.get_bounds().size.y, WaterToolScript.MIN_DEPTH)
		vol.configure_box(vol.get_center_xz(), Vector3(_water_tool.pending_footprint, d, _water_tool.pending_footprint))
	)

## Undo de un cambio de `level_y` de un volumen concreto.
func _push_water_edit_undo(label: String, vol, before_level: float) -> void:
	if vol == null:
		return
	var after_level: float = vol.profile.level_y
	_undo_redo.push_action(label, func():
		_set_water_level(vol, before_level)
	, func():
		_set_water_level(vol, after_level)
	)

func _set_water_level(vol, level: float) -> void:
	if vol == null or vol.profile == null:
		return
	vol.profile.level_y = level
	var fp: Vector2 = vol.get_footprint()
	var d: float = maxf(vol.get_bounds().size.y, WaterToolScript.MIN_DEPTH)
	vol.configure_box(vol.get_center_xz(), Vector3(fp.x, d, fp.y))

## Undo de un cambio de corriente (Agua F2).
func _push_water_current_undo(vol, before_current: Vector3) -> void:
	if vol == null or vol.profile == null:
		return
	var after_current: Vector3 = vol.profile.current_velocity
	_undo_redo.push_action("Corriente de agua", func():
		if vol.profile != null: vol.profile.current_velocity = before_current
	, func():
		if vol.profile != null: vol.profile.current_velocity = after_current
	)

## Undo de un cambio de viscosidad/arrastre (Agua F2).
func _push_water_drag_undo(vol, before_drag: Vector2) -> void:
	if vol == null or vol.profile == null:
		return
	var after_drag := Vector2(vol.profile.drag_linear, vol.profile.drag_quadratic)
	_undo_redo.push_action("Arrastre de agua", func():
		if vol.profile != null:
			vol.profile.drag_linear = before_drag.x
			vol.profile.drag_quadratic = before_drag.y
	, func():
		if vol.profile != null:
			vol.profile.drag_linear = after_drag.x
			vol.profile.drag_quadratic = after_drag.y
	)

## Undo de un cambio de oleaje (Agua F3).
func _push_water_waves_undo(vol, before_waves: bool) -> void:
	if vol == null or vol.profile == null:
		return
	var after_waves: bool = vol.profile.waves_enabled
	_undo_redo.push_action("Oleaje de agua", func():
		if vol.profile != null: vol.profile.waves_enabled = before_waves
	, func():
		if vol.profile != null: vol.profile.waves_enabled = after_waves
	)

func _sync_water_info(target) -> void:
	if _hud == null:
		return
	var mode_tag: String = "Área (paredes %s)" % ("ON" if _water_tool.area_walls_enabled else "OFF") if _water_tool.water_mode == WaterToolScript.WaterMode.AREA else "Rellenar hueco (horneado)"
	if target == null:
		_hud.set_info_text("🌊 [%s] | [M]: modo | [B]: paredes | [C]: corriente | [V]: arrastre | [O]: oleaje | Scroll: %.0fm" % [mode_tag, _water_tool.pending_footprint])
	elif target.mode == 1:
		_hud.set_info_text("🌊 Cuenca Y=%.1fm | Vol %.0f m³ | Corr %.1f m/s [C] | Olas: %s [O] | [V]: arrastre | Clic der: borrar" % [
			target.profile.level_y, target.basin_volume_m3, target.profile.current_velocity.length(),
			("ON" if target.profile.waves_enabled else "OFF")
		])
	else:
		_hud.set_info_text("🌊 Área Y=%.1fm | Huella %.0fm | Corr %.1f m/s [C] | Drag %.1f/%.2f [V] | Olas: %s [O] | Paredes %s [B]" % [
			target.profile.level_y, target.get_footprint().x,
			target.profile.current_velocity.length(),
			target.profile.drag_linear, target.profile.drag_quadratic,
			("ON" if target.profile.waves_enabled else "OFF"),
			("ON" if target.show_walls else "OFF")
		])

func _handle_left_click(hit_pos: Vector3) -> void:
	if is_structure_mode and _structure_tool:
		var before_st: Array[Dictionary] = _structure_tool.serialize()
		var did_change := false
		if _structure_demolish:
			did_change = _structure_tool.remove_structure_node(_last_hover_collider)
		else:
			did_change = _structure_tool.place_structure(_world_root, hit_pos, _structure_preset, _structure_yaw, _structure_snap) != null
		if did_change:
			var after_st: Array[Dictionary] = _structure_tool.serialize()
			_undo_redo.push_action("Estructura", func():
				_structure_tool.deserialize(_world_root, before_st)
			, func():
				_structure_tool.deserialize(_world_root, after_st)
			)
			_emit_world_changed()
		return
	match current_tool:
		TerrainTool.SCULPT:
			_flatten_target_y = hit_pos.y
			_apply_sculpt_at(hit_pos, Input.is_key_pressed(KEY_SHIFT) != _sculpt_lowering)
		TerrainTool.BIOME:
			_paint_biome_at(hit_pos)
		TerrainTool.ROAD:
			var before_rd: Dictionary = _road_network.capture_snapshot()
			var info: Dictionary = _road_network.add_waypoint(hit_pos)
			if info["added"]:
				var after_rd: Dictionary = _road_network.capture_snapshot()
				_undo_redo.push_action("Nodo vial", func():
					_road_network.restore_snapshot(before_rd); _rebuild_roads_and_embankments()
				, func():
					_road_network.restore_snapshot(after_rd); _rebuild_roads_and_embankments()
				)
				_rebuild_roads_and_embankments(); _emit_world_changed(); _refresh_hover_preview()
		TerrainTool.MINERALS:
			var ore_id := MineralVeinScript.ORE_TYPES[_selected_ore_idx]
			if use_voxel_terrain and _voxel_manager:
				var before_vn: Array[Dictionary] = _voxel_manager.serialize_veins()
				if _voxel_manager.place_mineral_vein(hit_pos, ore_id) != null:
					var after_vn: Array[Dictionary] = _voxel_manager.serialize_veins()
					_undo_redo.push_action("Veta mineral", func():
						_voxel_manager.deserialize_veins(before_vn)
					, func():
						_voxel_manager.deserialize_veins(after_vn)
					)
					_emit_world_changed()
			elif _chunk_manager and _chunk_manager.place_manual_mineral_vein(hit_pos, ore_id) != null:
				_emit_world_changed()
		TerrainTool.WATER:
			var before_ws: Array = _water_tool.serialize(_world_root)
			var vol = null
			if _water_tool.water_mode == WaterToolScript.WaterMode.FILL_BASIN:
				var space := get_world_3d().direct_space_state
				var res: Dictionary = _water_tool.place_basin_at(_world_root, space, hit_pos)
				if res.get("ok", false):
					vol = res.get("volume")
				elif _hud:
					_hud.set_info_text("⚠️ %s" % str(res.get("reason", "No se pudo rellenar el hueco.")))
			else:
				vol = _water_tool.place_at(_world_root, hit_pos)
			if vol != null:
				var after_ws: Array = _water_tool.serialize(_world_root)
				_undo_redo.push_action("Volumen de agua", func():
					_water_tool.deserialize(_world_root, before_ws)
				, func():
					_water_tool.deserialize(_world_root, after_ws)
				)
				_emit_world_changed(); _refresh_hover_preview()
				_sync_water_info(vol)

func _commit_voxel_sculpt_stroke() -> void:
	if _active_sculpt_dabs.is_empty() or _voxel_manager == null:
		return
	var dabs := _active_sculpt_dabs.duplicate()
	_active_sculpt_dabs.clear()
	_undo_redo.push_action("Escultura Voxel", func():
		for i in range(dabs.size() - 1, -1, -1):
			_voxel_manager.restore_region_buffer(dabs[i]["before"])
	, func():
		for i in range(dabs.size()):
			_voxel_manager.restore_region_buffer(dabs[i]["after"])
	)

func _apply_sculpt_at(hit_pos: Vector3, lower: bool) -> void:
	var eff_mode := _voxel_brush_mode
	if Input.is_key_pressed(KEY_SHIFT):
		if eff_mode == VoxelTerrainManagerScript.BrushMode.ELEVATE: eff_mode = VoxelTerrainManagerScript.BrushMode.DIG
		elif eff_mode == VoxelTerrainManagerScript.BrushMode.DIG: eff_mode = VoxelTerrainManagerScript.BrushMode.ELEVATE
	if tactile_delay_enabled:
		var col := Color(0.95, 0.40, 0.20, 0.42) if (eff_mode == VoxelTerrainManagerScript.BrushMode.DIG or lower) else Color(0.20, 0.90, 0.55, 0.42)
		_enqueue_tactile_dab({
			"kind": "sculpt",
			"pos": hit_pos,
			"radius": _brush_radius,
			"eff_mode": eff_mode,
			"lower": lower,
			"strength": _smooth_strength if eff_mode == VoxelTerrainManagerScript.BrushMode.SMOOTH else _brush_strength,
			"flatten_y": _flatten_target_y,
		}, col)
		return
	_apply_sculpt_dab_now(hit_pos, lower, eff_mode, _brush_radius, _smooth_strength if eff_mode == VoxelTerrainManagerScript.BrushMode.SMOOTH else _brush_strength, _flatten_target_y)

func _apply_sculpt_dab_now(hit_pos: Vector3, lower: bool, eff_mode: int, radius: float, eff_strength: float, flatten_y: float) -> void:
	if use_voxel_terrain and _voxel_manager != null:
		var before_buf: Dictionary = _voxel_manager.capture_region_buffer(hit_pos, radius)
		_voxel_manager.apply_brush(eff_mode, hit_pos, radius, eff_strength, flatten_y)
		var after_buf: Dictionary = _voxel_manager.capture_region_buffer(hit_pos, radius)
		if not before_buf.is_empty() and not after_buf.is_empty():
			_active_sculpt_dabs.append({ "before": before_buf, "after": after_buf })
			if not _is_sculpt_dragging and _tactile_queue.is_empty():
				_commit_voxel_sculpt_stroke()
		_emit_world_changed(); _refresh_hover_preview()
		return
	if not has_generated_terrain():
		_chunk_manager.height_amplitude = 0.0
		_chunk_manager.ensure_editable_base(hit_pos, 1)
	_chunk_manager.apply_sculpt_brush(hit_pos, radius, _brush_strength * (-1.0 if lower else 1.0))
	_emit_world_changed(); _refresh_hover_preview()

func _update_raycast_hover(screen_pos: Vector2) -> void:
	var cam: Camera3D = _cam_ctrl.camera if _cam_ctrl else null
	if cam == null or not is_inside_tree():
		_last_hover_valid = false; return
	var orig := cam.project_ray_origin(screen_pos); var dir := cam.project_ray_normal(screen_pos)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(orig, orig + dir * 600.0))
	if not hit.is_empty():
		_last_hover_pos = hit["position"]; _last_hover_collider = hit.get("collider"); _last_hover_valid = true
	else:
		_last_hover_collider = null
		var p_hit = Plane(Vector3.UP, 0.0).intersects_ray(orig, dir)
		_last_hover_valid = (p_hit != null)
		if _last_hover_valid: _last_hover_pos = p_hit
	_refresh_hover_preview()

func _refresh_hover_preview() -> void:
	if _previews == null: return
	if not is_active or not _last_hover_valid:
		_previews.hide_all()
		if _structure_tool: _structure_tool.hide_preview()
		return
	if is_structure_mode and _structure_tool:
		_previews.hide_all()
		_structure_tool.update_preview(_last_hover_pos, _structure_preset, _structure_yaw, _structure_snap, _structure_demolish)
		return
	if _structure_tool: _structure_tool.hide_preview()
	match current_tool:
		TerrainTool.SCULPT:
			var is_dig := (_voxel_brush_mode == VoxelTerrainManagerScript.BrushMode.DIG) if use_voxel_terrain else _sculpt_lowering
			_previews.update_sculpt_preview(_last_hover_pos, _brush_radius, Input.is_key_pressed(KEY_SHIFT) != is_dig)
		TerrainTool.MINERALS:
			var valid: bool = not _chunk_manager.is_on_road_footprint(_last_hover_pos.x, _last_hover_pos.z)
			_previews.update_mineral_preview(_last_hover_pos, MineralVeinScript.ORE_TYPES[_selected_ore_idx], valid)
		TerrainTool.ROAD:
			var all_nd: Array[Dictionary] = _road_network.get_all_node_positions() if _road_network else []
			var active_nd: Dictionary = _dragging_road_node if _dragging_road_node.get("found", false) else _hovered_road_node
			var drag_wps: Array[Vector3] = []
			var drag_closed: bool = false
			if _dragging_road_node.get("found", false) and _road_network:
				var dr_idx: int = int(_dragging_road_node.get("road_idx", -2))
				if dr_idx == -1:
					drag_wps = _road_network.current_waypoints
					drag_closed = _road_network.current_closed
				elif dr_idx >= 0 and dr_idx < _road_network.completed_roads.size():
					drag_wps = _road_network.completed_roads[dr_idx]["waypoints"]
					drag_closed = bool(_road_network.completed_roads[dr_idx]["closed"])
			var st: Dictionary = _previews.update_road_preview(_road_network.current_waypoints, _last_hover_pos, not _road_editor.edit_mode_active, all_nd, active_nd, drag_wps, drag_closed, _road_editor.selected_nodes, _road_editor.edit_mode_active)
			if _hud and st["preview_len"] > 0.0:
				var warn := " ⚠️ Suavizado R>=25m" if st["hairpins"] > 0 else ""
				_hud.set_info_text("🛣️ Vista Previa: %.1fm | R_min: %.1fm%s" % [st["preview_len"], st["min_radius"], warn])
		TerrainTool.BIOME:
			var col: Color = BiomeSplatMapScript.BIOME_COLORS[clampi(_selected_biome_idx, 0, BiomeSplatMapScript.BIOME_COLORS.size() - 1)]
			_previews.update_biome_preview(_last_hover_pos, _brush_radius, col)
		TerrainTool.WATER:
			# Sin geometría de preview propia: el agua es un volumen invisible
			# hasta que se coloca. Sólo se informa del volumen bajo el cursor.
			_previews.hide_all()
			_sync_water_info(_water_tool.find_nearest(_world_root, _last_hover_pos) if _world_root else null)
		_:
			_previews.hide_all()

func _sync_road_edit_hud() -> void:
	if _hud and _hud.has_method("set_road_edit_state"):
		_hud.set_road_edit_state(_road_editor.edit_mode_active, _road_editor.grid_snap_enabled)

func _apply_road_edit_with_undo(label: String, action_fn: Callable) -> bool:
	if _road_network == null:
		return false
	var before_snap: Dictionary = _road_network.capture_snapshot()
	if not bool(action_fn.call()):
		return false
	var after_snap: Dictionary = _road_network.capture_snapshot()
	_undo_redo.push_action(label, func():
		_road_network.restore_snapshot(before_snap); _rebuild_roads_and_embankments(); _refresh_hover_preview()
	, func():
		_road_network.restore_snapshot(after_snap); _rebuild_roads_and_embankments(); _refresh_hover_preview()
	)
	_rebuild_roads_and_embankments()
	_emit_world_changed()
	_refresh_hover_preview()
	return true

func _road_editor_copy() -> void:
	var n: int = _road_editor.copy_selected(_road_network)
	if _hud and n > 0:
		_hud.set_info_text("📋 %d RoadNodes copiados — pulsa Ctrl+V para pegar" % n)

func _road_editor_paste() -> void:
	_apply_road_edit_with_undo("Pegar RoadNodes", func() -> bool:
		return _road_editor.paste_clipboard(_road_network, _last_hover_pos, _last_hover_valid)
	)

func _road_editor_delete(whole_roads: bool) -> void:
	_apply_road_edit_with_undo("Borrar selección vial", func() -> bool:
		return _road_editor.delete_selected(_road_network, whole_roads)
	)

func _road_editor_elevate(delta_y: float) -> void:
	_apply_road_edit_with_undo("Altura grupo RoadNodes", func() -> bool:
		return _road_editor.elevate_selected(_road_network, delta_y)
	)

func _commit_road_node_drag() -> void:
	if not _dragging_road_node.get("found", false):
		return
	_dragging_road_node = {}
	if _drag_road_moved and _road_network:
		_rebuild_roads_and_embankments()
		_emit_world_changed()
		var before_snap: Dictionary = _drag_road_before_snap
		var after_snap: Dictionary = _road_network.capture_snapshot()
		_undo_redo.push_action("Mover RoadNode", func():
			_road_network.restore_snapshot(before_snap); _rebuild_roads_and_embankments()
		, func():
			_road_network.restore_snapshot(after_snap); _rebuild_roads_and_embankments()
		)
	_drag_road_moved = false
	_drag_road_before_snap = {}

func _elevate_hovered_road_node(delta_y: float) -> void:
	if _road_network == null or not _hovered_road_node.get("found", false):
		return
	var r_idx: int = int(_hovered_road_node["road_idx"])
	var n_idx: int = int(_hovered_road_node["node_idx"])
	var before_snap: Dictionary = _road_network.capture_snapshot()
	if _road_network.elevate_node(r_idx, n_idx, delta_y):
		var new_p: Vector3 = _road_network.current_waypoints[n_idx] if r_idx == -1 else _road_network.completed_roads[r_idx]["waypoints"][n_idx]
		_hovered_road_node["pos"] = new_p
		var after_snap: Dictionary = _road_network.capture_snapshot()
		_undo_redo.push_action("Altura RoadNode", func():
			_road_network.restore_snapshot(before_snap); _rebuild_roads_and_embankments()
		, func():
			_road_network.restore_snapshot(after_snap); _rebuild_roads_and_embankments()
		)
		_rebuild_roads_and_embankments()
		_emit_world_changed()
		_refresh_hover_preview()
		if _hud:
			_hud.set_info_text("🌉 Altura RoadNode: Y=%.1fm (Pilares automáticos si Y >= +2.0m sobre suelo)" % new_p.y)

func _delete_hovered_road_node(whole_road: bool = false) -> void:
	if _road_network == null or not _hovered_road_node.get("found", false):
		return
	var before_snap: Dictionary = _road_network.capture_snapshot()
	var r_idx: int = int(_hovered_road_node["road_idx"])
	var n_idx: int = int(_hovered_road_node["node_idx"])
	var changed: bool = _road_network.delete_road(r_idx) if whole_road else _road_network.delete_node(r_idx, n_idx)
	if changed:
		_hovered_road_node = {}
		var after_snap: Dictionary = _road_network.capture_snapshot()
		_undo_redo.push_action("Borrar vía" if whole_road else "Borrar RoadNode", func():
			_road_network.restore_snapshot(before_snap); _rebuild_roads_and_embankments()
		, func():
			_road_network.restore_snapshot(after_snap); _rebuild_roads_and_embankments()
		)
		_rebuild_roads_and_embankments()
		_emit_world_changed()
		_refresh_hover_preview()

func set_tactile_delay_enabled(enabled: bool) -> void:
	tactile_delay_enabled = enabled
	if not enabled:
		flush_tactile_queue()
	if _hud and _hud.has_method("set_tactile_delay_state"):
		_hud.set_tactile_delay_state(enabled)

func flush_tactile_queue() -> void:
	_tactile.flush(Callable(self, "_apply_tactile_item"))
	_commit_voxel_sculpt_stroke()
	_commit_biome_stroke()

func _clear_tactile_queue() -> void:
	_tactile.clear()

func _enqueue_tactile_dab(item: Dictionary, color: Color) -> void:
	_tactile.enqueue(item, color, _world_root)

func _apply_tactile_item(item: Dictionary) -> void:
	_tactile.free_marker(item)
	if str(item.get("kind", "")) == "biome":
		_apply_biome_dab_now(Vector3(item["pos"]), float(item["radius"]), int(item["biome_idx"]))
	else:
		_apply_sculpt_dab_now(Vector3(item["pos"]), bool(item["lower"]), int(item["eff_mode"]), float(item["radius"]), float(item["strength"]), float(item["flatten_y"]))

func _paint_biome_at(hit_pos: Vector3) -> void:
	if tactile_delay_enabled:
		var b_col: Color = BiomeSplatMapScript.BIOME_COLORS[clampi(_selected_biome_idx, 0, BiomeSplatMapScript.BIOME_COLORS.size() - 1)]
		_enqueue_tactile_dab({
			"kind": "biome",
			"pos": hit_pos,
			"radius": _brush_radius,
			"biome_idx": _selected_biome_idx,
		}, b_col)
		return
	_apply_biome_dab_now(hit_pos, _brush_radius, _selected_biome_idx)

func _apply_biome_dab_now(hit_pos: Vector3, radius: float, biome_idx: int) -> void:
	var before_snap: Dictionary = _biome_splat.capture_region(hit_pos, radius)
	_biome_splat.paint_circle(hit_pos, radius, biome_idx, 0.85)
	var after_snap: Dictionary = _biome_splat.capture_region(hit_pos, radius)
	_active_biome_dabs.append({ "before": before_snap, "after": after_snap })
	if not _is_sculpt_dragging and _tactile_queue.is_empty():
		_commit_biome_stroke()

func _commit_biome_stroke() -> void:
	if _active_biome_dabs.is_empty():
		return
	var dabs: Array[Dictionary] = _active_biome_dabs.duplicate()
	_active_biome_dabs.clear()
	_undo_redo.push_action("Pintar bioma", func():
		for i in range(dabs.size() - 1, -1, -1):
			_biome_splat.restore_region(dabs[i]["before"])
	, func():
		for i in range(dabs.size()):
			_biome_splat.restore_region(dabs[i]["after"])
	)

func _get_terrain_ground_y(wx: float, wz: float) -> float:
	if use_voxel_terrain and _voxel_manager and _voxel_manager.has_terrain():
		return _voxel_manager.get_terrain_only_height_at(wx, wz)
	if has_generated_terrain() and _chunk_manager:
		return _chunk_manager.get_height_at(wx, wz)
	return 0.0

func _carve_tunnel_bore(world_pos: Vector3, radius: float) -> void:
	if use_voxel_terrain and _voxel_manager and _voxel_manager.has_terrain():
		_voxel_manager.carve_tunnel_bore(world_pos, radius)

func _rebuild_roads_and_embankments() -> void:
	if _road_network == null or _world_root == null: return
	var carve_cb := Callable(self, "_carve_tunnel_bore") if use_voxel_terrain else Callable()
	var curves: Array[Curve3D] = _road_network.rebuild_network(_world_root, Callable(self, "_get_terrain_ground_y"), carve_cb)
	if _chunk_manager: _chunk_manager.set_road_curves(curves)

func _process(delta: float) -> void:
	if _tactile.poll_due(Callable(self, "_apply_tactile_item")) and _tactile.is_empty() and not _is_sculpt_dragging:
		_commit_voxel_sculpt_stroke()
		_commit_biome_stroke()
	if is_active and _cam_ctrl:
		_cam_ctrl.process_pan(delta)
		if use_voxel_terrain and _voxel_manager:
			_voxel_manager.set_viewer_anchor(_cam_ctrl.target)

## API programática compatible con tests y planos externos
func generate_road_from_waypoints(waypoints: Array[Vector3], closed: bool = false):
	_road_network.clear_all(); _road_network.current_waypoints = waypoints.duplicate(); _road_network.current_closed = closed
	_rebuild_roads_and_embankments(); _emit_world_changed()
	return _road_network.last_road_result

func get_road_mesh_node() -> Node3D: return _road_network._roads_container if _road_network else null
func get_chunk_manager(): return _chunk_manager
func get_voxel_manager(): return _voxel_manager
func get_road_network(): return _road_network
func get_vehicle_spawn_transform() -> Dictionary:
	return _structure_tool.get_vehicle_spawn_transform() if _structure_tool else { "has_spawn": false }

func save_map(path: String) -> bool:
	DirAccess.make_dir_recursive_absolute("user://maps")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	var data: Dictionary = {}
	if use_voxel_terrain and _voxel_manager:
		var db_path := path.get_basename() + ".sqlite"
		_voxel_manager.save_to_sqlite(db_path)
		data["terrain_engine"] = "voxel"
		data["voxel_seed"] = _voxel_manager.world_seed
		data["voxel_use_noise"] = _voxel_manager.is_using_noise()
		data["voxel_db"] = db_path
		data["voxel_veins"] = _voxel_manager.serialize_veins()
	elif _chunk_manager:
		data = _chunk_manager.serialize_world_edits()
		data["terrain_engine"] = "chunks"
	data["format_version"] = 2; data["roads"] = _road_network.serialize_roads() if _road_network else []
	if _structure_tool: data["structures"] = _structure_tool.serialize()
	# Agua: mismo estilo que "roads"/"structures" (Array de Dictionary).
	# Clave propia "water"; un mapa antiguo sin ella carga sin volúmenes.
	data["water"] = _water_tool.serialize(_world_root)
	var splat_b64: String = _biome_splat.serialize_base64()
	if splat_b64 != "": data["biome_splat"] = splat_b64
	file.store_string(JSON.stringify(data, "\t")); file.close()
	if _hud: _hud.set_info_text("💾 Mapa guardado: %s" % path)
	return true

func load_map(path: String) -> bool:
	if not FileAccess.file_exists(path):
		if _hud: _hud.set_info_text("⚠️ Mapa no encontrado: %s" % path)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return false
	var json := JSON.new()
	if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
		_undo_redo.clear(); _active_sculpt_dabs.clear(); _active_biome_dabs.clear()
		var data: Dictionary = json.data
		_biome_splat.deserialize_base64(str(data.get("biome_splat", "")))
		if _road_network and data.has("roads"): _road_network.deserialize_roads(data["roads"])
		if _structure_tool and data.has("structures") and data["structures"] is Array:
			_structure_tool.deserialize(_world_root, data["structures"])
		# Agua: retrocompatible. Sin clave "water" (mapa antiguo) se cargan
		# cero volúmenes y NO es un error.
		if data.has("water") and data["water"] is Array:
			_water_tool.deserialize(_world_root, data["water"])
		var engine: String = str(data.get("terrain_engine", "voxel" if use_voxel_terrain else "chunks"))
		if engine == "voxel" and use_voxel_terrain and _voxel_manager:
			if _chunk_manager: _chunk_manager.clear_all_chunks()
			var db_path: String = str(data.get("voxel_db", path.get_basename() + ".sqlite"))
			var v_seed: int = int(data.get("voxel_seed", 1337))
			var v_noise: bool = bool(data.get("voxel_use_noise", false))
			_voxel_manager.load_from_sqlite(db_path, v_noise, v_seed, 16.0)
			if data.has("voxel_veins") and data["voxel_veins"] is Array:
				_voxel_manager.deserialize_veins(data["voxel_veins"])
		elif _chunk_manager:
			if _voxel_manager: _voxel_manager.clear_world()
			_chunk_manager.deserialize_world_edits(data)
			_chunk_manager.ensure_editable_base(_cam_ctrl.target if _cam_ctrl else Vector3.ZERO, 2)
		_rebuild_roads_and_embankments(); _emit_world_changed()
	file.close()
	if _hud: _hud.set_info_text("📂 Mapa cargado: %s" % path)
	return true
