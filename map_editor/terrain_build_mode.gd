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

enum TerrainTool { SCULPT = 0, ROAD = 1, MINERALS = 2, GENERATE = 3 }
const ORE_DISPLAY_NAMES := { &"iron_ore": "Hierro", &"copper_ore": "Cobre", &"coal": "Carbón" }

@export var is_active: bool = false
var current_tool: int = TerrainTool.ROAD

var _hud = null
var _world_root: Node3D = null
var _chunk_manager = null
var _road_network = null
var _previews = null
var _cam_ctrl = null
var _reference_grid: Node3D = null

var _brush_radius: float = 8.0
var _brush_strength: float = 2.2
var _sculpt_lowering: bool = false
var _selected_ore_idx: int = 0
var _is_sculpt_dragging: bool = false
var _last_hover_valid: bool = false
var _last_hover_pos: Vector3 = Vector3.ZERO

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
		_world_root = external_world_container
		_rebuild_roads_and_embankments()

func _setup_world_root() -> void:
	if _world_root == null:
		_world_root = Node3D.new(); _world_root.name = "TerrainWorldRoot"; add_child(_world_root)
	if _chunk_manager == null:
		_chunk_manager = WorldChunkManagerScript.new(); _chunk_manager.name = "WorldChunkManager"; _world_root.add_child(_chunk_manager)
	if _road_network == null:
		_road_network = RoadNetworkToolScript.new()

func _setup_hud() -> void:
	_hud = HudTerrainBuildScript.new(); _hud.name = "HudTerrainBuild"; add_child(_hud)
	_hud.tool_selected.connect(_on_tool_selected)
	_hud.generate_requested.connect(_on_generate_requested)
	_hud.save_map_requested.connect(func(): save_map("user://maps/default_map.rsdmap"))
	_hud.load_map_requested.connect(func(): load_map("user://maps/default_map.rsdmap"))
	_hud.sculpt_mode_toggled.connect(func(): _sculpt_lowering = not _sculpt_lowering; _sync_preview())
	_hud.brush_radius_changed.connect(func(d: float): _brush_radius = clampf(_brush_radius + d, 4.0, 24.0); _sync_preview())
	_hud.ore_type_cycled.connect(func(): _selected_ore_idx = (_selected_ore_idx + 1) % MineralVeinScript.ORE_TYPES.size(); _sync_preview())
	_hud.road_finish_requested.connect(_finish_road_segment)
	_hud.road_undo_requested.connect(_undo_road_node)
	_hud.road_clear_requested.connect(_clear_all_roads)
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

func activate() -> void:
	is_active = true; visible = true; process_mode = Node.PROCESS_MODE_INHERIT
	if _hud: _hud.visible = true
	if _reference_grid: _reference_grid.visible = not has_generated_terrain()
	if _cam_ctrl: _cam_ctrl.apply(self)
	_sync_preview()
	if is_inside_tree() and get_viewport():
		_update_raycast_hover(get_viewport().get_mouse_position())

func deactivate() -> void:
	is_active = false; _is_sculpt_dragging = false; visible = false; process_mode = Node.PROCESS_MODE_DISABLED
	if _hud: _hud.visible = false
	if _reference_grid: _reference_grid.visible = false
	if _previews: _previews.hide_all()

func has_generated_terrain() -> bool:
	return _chunk_manager != null and _chunk_manager.get_loaded_chunk_count() > 0

func has_generated_world() -> bool:
	return has_generated_terrain() or (_road_network != null and _road_network.has_any_road())

func get_spawn_height_at(wx: float, wz: float) -> float:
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
	if _road_network: _road_network.clear_all()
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
	_refresh_hover_preview()

func _unhandled_input(event: InputEvent) -> void:
	if not is_active: return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode >= KEY_1 and ke.keycode <= KEY_4:
			if _hud: _hud.select_tool(ke.keycode - KEY_1)
			get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_TAB:
			if current_tool == TerrainTool.MINERALS: _selected_ore_idx = (_selected_ore_idx + 1) % MineralVeinScript.ORE_TYPES.size()
			elif current_tool == TerrainTool.SCULPT: _sculpt_lowering = not _sculpt_lowering
			_sync_preview(); get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_BRACKETLEFT:
			_brush_radius = clampf(_brush_radius - 2.0, 4.0, 24.0); _sync_preview(); get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_BRACKETRIGHT:
			_brush_radius = clampf(_brush_radius + 2.0, 4.0, 24.0); _sync_preview(); get_viewport().set_input_as_handled(); return
		elif ke.keycode == KEY_BACKSPACE and current_tool == TerrainTool.ROAD:
			_undo_road_node(); get_viewport().set_input_as_handled(); return
		elif (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER) and current_tool == TerrainTool.ROAD:
			_finish_road_segment(); get_viewport().set_input_as_handled(); return

	if _cam_ctrl and _cam_ctrl.handle_mouse_input(event, get_viewport()): return
	if event is InputEventMouseMotion:
		_update_raycast_hover((event as InputEventMouseMotion).position)
		if _is_sculpt_dragging and current_tool == TerrainTool.SCULPT and _last_hover_valid:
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
	match current_tool:
		TerrainTool.SCULPT:
			_apply_sculpt_at(hit_pos, Input.is_key_pressed(KEY_SHIFT) != _sculpt_lowering)
		TerrainTool.ROAD:
			var info: Dictionary = _road_network.add_waypoint(hit_pos)
			if info["added"]:
				_rebuild_roads_and_embankments(); _emit_world_changed(); _refresh_hover_preview()
		TerrainTool.MINERALS:
			var ore_id := MineralVeinScript.ORE_TYPES[_selected_ore_idx]
			if _chunk_manager.place_manual_mineral_vein(hit_pos, ore_id) != null:
				_emit_world_changed()
				if _hud: _hud.set_info_text("💎 Veta de %s colocada en (%.1f, %.1f)" % [ORE_DISPLAY_NAMES[ore_id], hit_pos.x, hit_pos.z])

func _apply_sculpt_at(hit_pos: Vector3, lower: bool) -> void:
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
		_last_hover_pos = hit["position"]; _last_hover_valid = true
	else:
		var p_hit = Plane(Vector3.UP, 0.0).intersects_ray(orig, dir)
		_last_hover_valid = (p_hit != null)
		if _last_hover_valid: _last_hover_pos = p_hit
	_refresh_hover_preview()

func _refresh_hover_preview() -> void:
	if _previews == null: return
	if not is_active or not _last_hover_valid: _previews.hide_all(); return
	match current_tool:
		TerrainTool.SCULPT:
			_previews.update_sculpt_preview(_last_hover_pos, _brush_radius, Input.is_key_pressed(KEY_SHIFT) != _sculpt_lowering)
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
	if is_active and _cam_ctrl: _cam_ctrl.process_pan(delta)

## API programática compatible con tests y planos externos
func generate_road_from_waypoints(waypoints: Array[Vector3], closed: bool = false):
	_road_network.clear_all(); _road_network.current_waypoints = waypoints.duplicate(); _road_network.current_closed = closed
	_rebuild_roads_and_embankments(); _emit_world_changed()
	return _road_network.last_road_result

func get_road_mesh_node() -> Node3D: return _road_network._roads_container if _road_network else null
func get_chunk_manager(): return _chunk_manager
func get_road_network(): return _road_network

func save_map(path: String) -> bool:
	DirAccess.make_dir_recursive_absolute("user://maps")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	var data: Dictionary = _chunk_manager.serialize_world_edits() if _chunk_manager else {}
	data["format_version"] = 2; data["roads"] = _road_network.serialize_roads() if _road_network else []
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
		if _chunk_manager:
			_chunk_manager.deserialize_world_edits(data)
			_chunk_manager.ensure_editable_base(_cam_ctrl.target if _cam_ctrl else Vector3.ZERO, 2)
		_rebuild_roads_and_embankments(); _emit_world_changed()
	file.close()
	if _hud: _hud.set_info_text("📂 Mapa cargado: %s" % path)
	return true
