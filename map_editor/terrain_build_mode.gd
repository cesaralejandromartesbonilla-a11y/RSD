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

enum TerrainTool { SCULPT = 0, ROAD = 1, MINERALS = 2, GENERATE = 3 }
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
			_road_network.use_v3_road = not _road_network.use_v3_road
			_hud.set_road_v3_state(_road_network.use_v3_road)
			_rebuild_roads_and_embankments()
	)
	_hud.road_v3_cfg_changed.connect(func(key: String, val: Variant):
		if _road_network:
			_road_network.v3_cfg[key] = val
			_rebuild_roads_and_embankments()
	)
	_hud.clear_terrain_requested.connect(_clear_all_world)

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
	is_active = false; _is_sculpt_dragging = false; _is_resizing_radius = false; visible = false; process_mode = Node.PROCESS_MODE_DISABLED
	if _hud: _hud.visible = false
	if _reference_grid: _reference_grid.visible = false
	if _previews: _previews.hide_all()
	if _structure_tool: _structure_tool.hide_preview()

func set_structure_mode_enabled(enabled: bool) -> void:
	is_structure_mode = enabled
	_is_sculpt_dragging = false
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
	if _chunk_manager: _chunk_manager.clear_all_chunks()
	if _voxel_manager: _voxel_manager.clear_world()
	if _road_network: _road_network.clear_all()
	if _structure_tool: _structure_tool.clear_all()
	_emit_world_changed(); _refresh_hover_preview()
	if _hud: _hud.set_info_text("🧹 Terreno y carreteras limpiados")

func _finish_road_segment() -> void:
	if _road_network and _road_network.finish_current_road():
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
	_refresh_hover_preview()

func _unhandled_input(event: InputEvent) -> void:
	if not is_active: return
	if _map_dialog and _map_dialog.visible: return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_G:
			set_structure_mode_enabled(not is_structure_mode)
			get_viewport().set_input_as_handled(); return
		if is_structure_mode:
			if ke.keycode >= KEY_1 and ke.keycode <= KEY_7:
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
		if ke.keycode >= KEY_1 and ke.keycode <= KEY_4:
			if _hud: _hud.select_tool(ke.keycode - KEY_1)
			get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_TAB:
			if current_tool == TerrainTool.MINERALS: _selected_ore_idx = (_selected_ore_idx + 1) % MineralVeinScript.ORE_TYPES.size()
			elif current_tool == TerrainTool.SCULPT:
				if use_voxel_terrain: _voxel_brush_mode = (_voxel_brush_mode + 1) % 4
				else: _sculpt_lowering = not _sculpt_lowering
			_sync_preview(); get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_R and current_tool == TerrainTool.SCULPT and not is_structure_mode:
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

	if _cam_ctrl and _cam_ctrl.handle_mouse_input(event, get_viewport()): return
	if event is InputEventMouseMotion:
		_update_raycast_hover((event as InputEventMouseMotion).position)
		if _is_sculpt_dragging and current_tool == TerrainTool.SCULPT and _last_hover_valid:
			var now_ms := Time.get_ticks_msec()
			if _last_sculpt_pos == Vector3.INF or _last_hover_pos.distance_to(_last_sculpt_pos) >= 1.2 or (now_ms - _last_sculpt_msec) >= 120:
				_last_sculpt_pos = _last_hover_pos
				_last_sculpt_msec = now_ms
				_apply_sculpt_at(_last_hover_pos, Input.is_key_pressed(KEY_SHIFT) != _sculpt_lowering)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_update_raycast_hover(mb.position)
				if _last_hover_valid:
					_handle_left_click(_last_hover_pos)
					if current_tool == TerrainTool.SCULPT: _is_sculpt_dragging = true
					get_viewport().set_input_as_handled()
			else:
				_is_sculpt_dragging = false

func _handle_left_click(hit_pos: Vector3) -> void:
	if is_structure_mode and _structure_tool:
		if _structure_demolish:
			if _structure_tool.remove_structure_node(_last_hover_collider):
				_emit_world_changed()
				if _hud: _hud.set_info_text("🗑️ Estructura eliminada")
		else:
			_structure_tool.place_structure(_world_root, hit_pos, _structure_preset, _structure_yaw, _structure_snap)
			_emit_world_changed()
			if _hud: _hud.set_info_text("🏗️ %s colocada (Rot: %.0f°)" % [StructureBuilderScript.PRESETS[_structure_preset]["name"], _structure_yaw])
		return
	match current_tool:
		TerrainTool.SCULPT:
			_flatten_target_y = hit_pos.y
			_apply_sculpt_at(hit_pos, Input.is_key_pressed(KEY_SHIFT) != _sculpt_lowering)
		TerrainTool.ROAD:
			var info: Dictionary = _road_network.add_waypoint(hit_pos)
			if info["added"]:
				_rebuild_roads_and_embankments(); _emit_world_changed(); _refresh_hover_preview()
		TerrainTool.MINERALS:
			var ore_id := MineralVeinScript.ORE_TYPES[_selected_ore_idx]
			var placed_vein = null
			if use_voxel_terrain and _voxel_manager:
				placed_vein = _voxel_manager.place_mineral_vein(hit_pos, ore_id)
			elif _chunk_manager:
				placed_vein = _chunk_manager.place_manual_mineral_vein(hit_pos, ore_id)
			if placed_vein != null:
				_emit_world_changed()
				if _hud: _hud.set_info_text("💎 Veta de %s colocada en (%.1f, %.1f)" % [ORE_DISPLAY_NAMES[ore_id], hit_pos.x, hit_pos.z])

func _apply_sculpt_at(hit_pos: Vector3, lower: bool) -> void:
	if use_voxel_terrain and _voxel_manager != null:
		var eff_mode := _voxel_brush_mode
		if Input.is_key_pressed(KEY_SHIFT):
			if eff_mode == VoxelTerrainManagerScript.BrushMode.ELEVATE: eff_mode = VoxelTerrainManagerScript.BrushMode.DIG
			elif eff_mode == VoxelTerrainManagerScript.BrushMode.DIG: eff_mode = VoxelTerrainManagerScript.BrushMode.ELEVATE
		_voxel_manager.apply_brush(eff_mode, hit_pos, _brush_radius, _brush_strength, _flatten_target_y)
		_emit_world_changed(); _refresh_hover_preview()
		return
	if not has_generated_terrain():
		_chunk_manager.height_amplitude = 0.0
		_chunk_manager.ensure_editable_base(hit_pos, 1)
	_chunk_manager.apply_sculpt_brush(hit_pos, _brush_radius, _brush_strength * (-1.0 if lower else 1.0))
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
			var st: Dictionary = _previews.update_road_preview(_road_network.current_waypoints, _last_hover_pos, true)
			if _hud and st["preview_len"] > 0.0:
				var warn := " ⚠️ Suavizado R>=25m" if st["hairpins"] > 0 else ""
				_hud.set_info_text("🛣️ Vista Previa: %.1fm | R_min: %.1fm%s" % [st["preview_len"], st["min_radius"], warn])
		_:
			_previews.hide_all()

func _rebuild_roads_and_embankments() -> void:
	if _road_network == null or _world_root == null: return
	var curves: Array[Curve3D] = _road_network.rebuild_network(_world_root)
	if _chunk_manager: _chunk_manager.set_road_curves(curves)

func _process(delta: float) -> void:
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
		var data: Dictionary = json.data
		if _road_network and data.has("roads"): _road_network.deserialize_roads(data["roads"])
		if _structure_tool and data.has("structures") and data["structures"] is Array:
			_structure_tool.deserialize(_world_root, data["structures"])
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
