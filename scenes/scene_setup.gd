## scene_setup.gd
## Orquestador central — máquina de estados MAIN_MENU / BUILD / CATALOG / DRIVE / BLUEPRINT / BUILD_TERRAIN.
## Delega cámara, mundo/limpieza y cableado de señales a helpers en scenes/.

class_name SceneSetup
extends Node3D

const VehicleValidator = preload("res://core/vehicle_validator.gd")
const VehicleChecksDialogScript = preload("res://ui/vehicle_checks_dialog.gd")
const ShortcutsDialogScript = preload("res://ui/shortcuts_dialog.gd")
const ModeSwitchMenuScript = preload("res://ui/mode_switch_menu.gd")
const MainMenuScript = preload("res://ui/main_menu.gd")
const TerrainBuildModeScript = preload("res://map_editor/terrain_build_mode.gd")
const RaceTimerHudScript = preload("res://driving/race_timer_hud.gd")
const SceneSetupCamera = preload("res://scenes/scene_setup_camera.gd")
const SceneSetupWorld = preload("res://scenes/scene_setup_world.gd")
const SceneSetupSignals = preload("res://scenes/scene_setup_signals.gd")
const UserPreferences = preload("res://core/user_preferences.gd")

enum GameState { BUILD, CATALOG, DRIVE, BLUEPRINT, BUILD_TERRAIN, MAIN_MENU }
var _state: GameState = GameState.MAIN_MENU
var _pending_drive_override: bool = false

## Agua F4: segundos continuos en agua peligrosa antes de devolver el
## vehículo al punto de aparición.
const DANGER_RESET_SECONDS := 1.5

## Último punto/giro de aparición al entrar en modo conducción (para el
## reinicio por agua peligrosa).
var _last_drive_spawn: Vector3 = Vector3.ZERO
var _last_drive_yaw: float = 0.0
var _danger_elapsed: float = 0.0

## Ajustes rápidos de game feel (Arcade A4), persistidos en user://settings.cfg.
var _game_feel: Dictionary = {}

@export var grid_cell_size: float = 1.0
@export var floor_half_size: float = 22.0
@export var spawn_position: Vector3 = Vector3(0, 1.5, 0)

var _build_mode: Node3D = null
var _vehicle_spawner: Node3D = null
var _catalog: Node = null
var _hud: Node = null
var _blueprint_dialog: Node = null
var _vehicle_checks_dialog: Node = null
var _shortcuts_dialog: Node = null
var _mode_switch_menu: Node = null
var _main_menu: Node = null
var _terrain_build_mode: Node3D = null
var _race_timer_hud = null
var _world_container: Node3D = null
var _camera: Camera3D = null
var _cam_ctrl := SceneSetupCamera.new()

func _ready() -> void:
	SceneSetupWorld.setup_floor(self, floor_half_size)
	_build_mode = get_node_or_null("BuildMode") as Node3D
	_vehicle_spawner = get_node_or_null("VehicleSpawner") as Node3D
	_camera = get_node_or_null("Camera3D") as Camera3D
	if _build_mode == null: push_error("[SceneSetup] Falta nodo 'BuildMode'")
	if _vehicle_spawner == null: push_error("[SceneSetup] Falta nodo 'VehicleSpawner'")

	_catalog = _spawn_script_node("res://ui/catalog_screen.gd", "CatalogScreen")
	if _catalog != null: _catalog.set("build_mode_node", _build_mode)
	_hud = _spawn_script_node("res://ui/hud_build.gd", "HudBuild")
	_blueprint_dialog = _spawn_script_node("res://ui/blueprint_dialog.gd", "BlueprintDialog")
	if _blueprint_dialog != null: _blueprint_dialog.call("set_build_mode_node", _build_mode)

	_vehicle_checks_dialog = VehicleChecksDialogScript.new()
	_vehicle_checks_dialog.name = "VehicleChecksDialog"
	_vehicle_checks_dialog.set_build_mode(_build_mode)
	add_child(_vehicle_checks_dialog)

	_shortcuts_dialog = ShortcutsDialogScript.new()
	_shortcuts_dialog.name = "ShortcutsDialog"
	add_child(_shortcuts_dialog)

	_world_container = Node3D.new()
	_world_container.name = "GeneratedWorldContainer"
	_world_container.visible = false
	add_child(_world_container)
	_terrain_build_mode = TerrainBuildModeScript.new()
	_terrain_build_mode.name = "TerrainBuildMode"
	_terrain_build_mode.setup(_camera, _world_container)
	if _terrain_build_mode.has_signal("world_state_changed"):
		_terrain_build_mode.world_state_changed.connect(_on_world_state_changed)
	add_child(_terrain_build_mode)
	_race_timer_hud = RaceTimerHudScript.new()
	_race_timer_hud.name = "RaceTimerHud"
	add_child(_race_timer_hud)
	if _terrain_build_mode.has_method("set_voxel_mode_enabled"):
		_terrain_build_mode.call("set_voxel_mode_enabled", true)

	_mode_switch_menu = ModeSwitchMenuScript.new()
	_mode_switch_menu.name = "ModeSwitchMenu"
	add_child(_mode_switch_menu)
	_mode_switch_menu.mode_selected.connect(_on_mode_switch_requested)
	if _mode_switch_menu.has_signal("main_menu_requested"):
		_mode_switch_menu.main_menu_requested.connect(_enter_main_menu)
	if _mode_switch_menu.has_signal("fuel_consumption_toggled"):
		_mode_switch_menu.fuel_consumption_toggled.connect(_on_fuel_consumption_toggled)

	_main_menu = MainMenuScript.new()
	_main_menu.name = "MainMenu"
	add_child(_main_menu)
	_main_menu.vehicle_mode_requested.connect(_enter_build)
	_main_menu.terrain_mode_requested.connect(_enter_build_terrain)
	_main_menu.drive_mode_requested.connect(_try_enter_drive)
	_main_menu.fuel_consumption_toggled.connect(_on_fuel_consumption_toggled)
	_main_menu.physics_mode_selected.connect(_on_physics_mode_selected)
	_main_menu.game_feel_changed.connect(_on_game_feel_changed)
	_main_menu.quit_requested.connect(func() -> void: get_tree().quit())

	_game_feel = UserPreferences.load_game_feel()
	if _main_menu.has_method("set_game_feel"):
		_main_menu.call("set_game_feel", _game_feel)

	var saved_mode := UserPreferences.load_physics_mode()
	if _vehicle_spawner != null and "physics_mode" in _vehicle_spawner:
		_vehicle_spawner.set("physics_mode", saved_mode)
	if _main_menu != null and _main_menu.has_method("set_physics_mode"):
		_main_menu.call("set_physics_mode", saved_mode)

	SceneSetupSignals.connect_all(self, _build_mode, _hud, _catalog, _blueprint_dialog)
	_enter_main_menu()
	print("[SceneSetup] ✅ Listo — estado: MAIN_MENU")

func _spawn_script_node(path: String, node_name: String) -> Node:
	var script := load(path)
	if script == null:
		push_error("[SceneSetup] %s no encontrado" % path)
		return null
	var n: Node = script.new()
	n.name = node_name
	add_child(n)
	return n

func _close_utility_dialogs() -> void:
	if _vehicle_checks_dialog != null and _vehicle_checks_dialog.visible: _vehicle_checks_dialog.close()
	if _shortcuts_dialog != null and _shortcuts_dialog.visible: _shortcuts_dialog.close()

func _toggle_vehicle_checks() -> void:
	if _vehicle_checks_dialog != null: _vehicle_checks_dialog.toggle_dialog()

func _toggle_shortcuts() -> void:
	if _shortcuts_dialog != null:
		var ctx: String = "drive" if _state == GameState.DRIVE else (
			str(_hud.call("get_active_tool_context")) if (_hud != null and _hud.has_method("get_active_tool_context")) else "build"
		)
		if _shortcuts_dialog.has_method("set_context"): _shortcuts_dialog.call("set_context", ctx)
		_shortcuts_dialog.toggle_dialog()

func _on_physics_mode_selected(mode: String) -> void:
	UserPreferences.save_physics_mode(mode)
	if _vehicle_spawner != null and "physics_mode" in _vehicle_spawner:
		_vehicle_spawner.set("physics_mode", mode)
	print("[SceneSetup] ⚙️ Modo físico seleccionado (persistido): %s" % mode)

func _on_fuel_consumption_toggled(enabled: bool) -> void:
	var vg := get_node_or_null("/root/VehicleGraph")
	if vg != null and "fuel_consumption_enabled" in vg: vg.set("fuel_consumption_enabled", enabled)
	if _vehicle_spawner != null and _vehicle_spawner.get("drive_controller") != null:
		var dc = _vehicle_spawner.get("drive_controller")
		if dc != null and "fuel_consumption_enabled" in dc: dc.set("fuel_consumption_enabled", enabled)
	if _mode_switch_menu != null and _mode_switch_menu.has_method("set_fuel_consumption_enabled"):
		_mode_switch_menu.call("set_fuel_consumption_enabled", enabled)
	if _main_menu != null and _main_menu.has_method("set_fuel_consumption_enabled"):
		_main_menu.call("set_fuel_consumption_enabled", enabled)

## Arcade A4: persiste y aplica en caliente los ajustes de game feel.
func _on_game_feel_changed(settings: Dictionary) -> void:
	_game_feel = UserPreferences.save_game_feel(settings)
	_apply_game_feel_live()

## Aplica los ajustes al backend Arcade del vehículo actual, si lo hay.
## En Simulación se guardan para el próximo spawn Arcade.
func _apply_game_feel_live() -> void:
	if _vehicle_spawner == null:
		return
	var dc = _vehicle_spawner.get("drive_controller")
	if dc == null:
		return
	var backend = dc.get("backend")
	if backend == null or not ("steer_sensitivity" in backend):
		return
	backend.set("steer_sensitivity", float(_game_feel.get("steer_sensitivity", 1.0)))
	backend.set("air_control_scale", float(_game_feel.get("air_control", 1.0)))
	backend.set("suspension_stiffness_scale", float(_game_feel.get("suspension_stiffness", 1.0)))

func _on_world_state_changed(has_terrain: bool, _has_roads: bool) -> void:
	if _state == GameState.BUILD_TERRAIN:
		SceneSetupWorld.set_workshop_floor_enabled(self, not has_terrain)
		SceneSetupWorld.set_generated_world_active(_world_container, _terrain_build_mode, true)

func _on_mode_switch_requested(target_mode: int) -> void:
	match target_mode:
		GameState.BUILD: _enter_build()
		GameState.BUILD_TERRAIN: _enter_build_terrain()
		GameState.DRIVE: _try_enter_drive()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if not ke.alt_pressed and not ke.ctrl_pressed:
			if ke.keycode == KEY_X and _state == GameState.BUILD:
				get_viewport().set_input_as_handled(); _toggle_vehicle_checks(); return
			elif ke.keycode == KEY_F1:
				get_viewport().set_input_as_handled()
				if _state == GameState.BUILD_TERRAIN and _terrain_build_mode and _terrain_build_mode.has_method("toggle_shortcuts_panel"):
					_terrain_build_mode.call("toggle_shortcuts_panel")
				else:
					_toggle_shortcuts()
				return
			elif ke.keycode == KEY_F5:
				get_viewport().set_input_as_handled()
				if _state == GameState.BUILD: _enter_build_terrain()
				elif _state == GameState.BUILD_TERRAIN or _state == GameState.DRIVE: _enter_build()
				return
		if ke.alt_pressed and _state == GameState.BUILD and _build_mode:
			if ke.keycode == KEY_Z and _build_mode.has_method("undo"):
				get_viewport().set_input_as_handled(); _build_mode.call("undo"); return
			elif ke.keycode == KEY_Y and _build_mode.has_method("redo"):
				get_viewport().set_input_as_handled(); _build_mode.call("redo"); return
		if ke.ctrl_pressed:
			if ke.keycode == KEY_S:
				get_viewport().set_input_as_handled()
				if _state == GameState.BUILD_TERRAIN and _terrain_build_mode: _terrain_build_mode.call("open_save_dialog")
				else: _open_save_blueprint()
				return
			elif ke.keycode == KEY_L:
				get_viewport().set_input_as_handled()
				if _state == GameState.BUILD_TERRAIN and _terrain_build_mode: _terrain_build_mode.call("open_load_dialog")
				else: _open_load_blueprint()
				return
			elif ke.keycode == KEY_N:
				get_viewport().set_input_as_handled(); _clear_vehicle(); return

	if event.is_action_pressed("open_catalog") and (_state == GameState.BUILD or _state == GameState.CATALOG):
		get_viewport().set_input_as_handled()
		if _state == GameState.BUILD: _enter_catalog()
		elif _catalog and _catalog.has_method("close"): _catalog.call("close")
	elif event.is_action_pressed("toggle_build_drive"):
		get_viewport().set_input_as_handled()
		if _state == GameState.BUILD or _state == GameState.BUILD_TERRAIN: _try_enter_drive()
		elif _state == GameState.DRIVE: _enter_build()

	if _state == GameState.DRIVE:
		_cam_ctrl.handle_drive_input(event)

func _enter_main_menu() -> void:
	SceneSetupWorld.cleanup_all_spawned_resources(self)
	_close_utility_dialogs()
	if _catalog != null and _catalog.has_method("close") and _catalog.visible: _catalog.call("close")
	_state = GameState.MAIN_MENU
	_pending_drive_override = false
	_cam_ctrl.reset_target()
	if _terrain_build_mode and _terrain_build_mode.has_method("deactivate"): _terrain_build_mode.call("deactivate")
	if _vehicle_spawner and _vehicle_spawner.has_method("despawn"): _vehicle_spawner.call("despawn")
	if _build_mode: _build_mode.visible = false; _build_mode.process_mode = Node.PROCESS_MODE_DISABLED
	if _hud: _hud.visible = false
	if _race_timer_hud: _race_timer_hud.reset_and_hide()
	if _mode_switch_menu: _mode_switch_menu.visible = false
	SceneSetupWorld.set_generated_world_active(_world_container, _terrain_build_mode, false)
	SceneSetupWorld.set_workshop_floor_enabled(self, true)
	if _main_menu and _main_menu.has_method("open"): _main_menu.call("open")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _enter_build() -> void:
	if _main_menu and _main_menu.has_method("close"): _main_menu.call("close")
	if _mode_switch_menu: _mode_switch_menu.visible = true
	SceneSetupWorld.cleanup_all_spawned_resources(self)
	_state = GameState.BUILD
	_pending_drive_override = false
	_cam_ctrl.reset_target()
	if _terrain_build_mode and _terrain_build_mode.has_method("deactivate"): _terrain_build_mode.call("deactivate")
	var has_custom := false; var w_pos := Vector3.ZERO; var w_yaw := 0.0
	if _terrain_build_mode and _terrain_build_mode.has_method("get_vehicle_spawn_transform"):
		var sp: Dictionary = _terrain_build_mode.call("get_vehicle_spawn_transform")
		if sp.get("has_spawn", false):
			has_custom = true; w_pos = sp["position"] + Vector3(0.0, 0.35, 0.0); w_yaw = float(sp.get("yaw_deg", 0.0))
	SceneSetupWorld.set_generated_world_active(_world_container, _terrain_build_mode, has_custom)
	SceneSetupWorld.set_workshop_floor_enabled(self, not has_custom)
	if has_custom and _terrain_build_mode and _terrain_build_mode.has_method("bake_voxel_for_drive"):
		_terrain_build_mode.call("bake_voxel_for_drive", w_pos)
	if _mode_switch_menu and _mode_switch_menu.has_method("set_active_mode"): _mode_switch_menu.call("set_active_mode", GameState.BUILD)
	if _build_mode:
		_build_mode.visible = true; _build_mode.process_mode = Node.PROCESS_MODE_INHERIT
		if _build_mode.has_method("set_workshop_origin"): _build_mode.call("set_workshop_origin", w_pos, w_yaw)
		elif _build_mode.has_method("_apply_camera"): _build_mode.call("_apply_camera")
		if _build_mode.has_method("recalculate_powertrain"): _build_mode.call("recalculate_powertrain")
	if _vehicle_spawner and _vehicle_spawner.has_method("despawn"): _vehicle_spawner.call("despawn")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hud and _hud.has_method("set_build_mode_hints"): _hud.call("set_build_mode_hints")
	if _hud: _hud.visible = true

func _enter_build_terrain() -> void:
	if _main_menu and _main_menu.has_method("close"): _main_menu.call("close")
	if _mode_switch_menu: _mode_switch_menu.visible = true
	SceneSetupWorld.cleanup_all_spawned_resources(self)
	_close_utility_dialogs()
	_state = GameState.BUILD_TERRAIN
	_pending_drive_override = false
	_cam_ctrl.reset_target()
	if _vehicle_spawner and _vehicle_spawner.has_method("despawn"): _vehicle_spawner.call("despawn")
	if _build_mode: _build_mode.visible = false; _build_mode.process_mode = Node.PROCESS_MODE_DISABLED
	if _hud: _hud.visible = false
	if _terrain_build_mode and _terrain_build_mode.has_method("activate"): _terrain_build_mode.call("activate")
	if _race_timer_hud: _race_timer_hud.reset_and_hide()
	var has_terrain: bool = _terrain_build_mode != null and _terrain_build_mode.has_method("has_generated_terrain") and _terrain_build_mode.call("has_generated_terrain")
	SceneSetupWorld.set_generated_world_active(_world_container, _terrain_build_mode, true)
	SceneSetupWorld.set_workshop_floor_enabled(self, not has_terrain)
	if _mode_switch_menu and _mode_switch_menu.has_method("set_active_mode"): _mode_switch_menu.call("set_active_mode", GameState.BUILD_TERRAIN)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _enter_catalog() -> void:
	if _state != GameState.BUILD: return
	_close_utility_dialogs()
	_pending_drive_override = false
	_state = GameState.CATALOG
	if _catalog and _catalog.has_method("open"): _catalog.call("open")

func _try_enter_drive() -> void:
	SceneSetupWorld.cleanup_all_spawned_resources(self)
	_close_utility_dialogs()
	if not VehicleGraph.is_valid():
		push_warning("[SceneSetup] Vehículo vacío — no se puede conducir")
		if _state == GameState.MAIN_MENU:
			_enter_build()
			if _hud and _hud.has_method("show_warning"): _hud.call("show_warning", "⚠ Coloca al menos una pieza primero", true)
		elif _state == GameState.BUILD_TERRAIN:
			if _terrain_build_mode and _terrain_build_mode.get("_hud"):
				_terrain_build_mode.get("_hud").call("set_info_text", "⚠️ Construye un vehículo en el Taller [F1] primero antes de conducir")
			if _mode_switch_menu and _mode_switch_menu.has_method("set_active_mode"): _mode_switch_menu.call("set_active_mode", GameState.BUILD_TERRAIN)
		elif _hud and _hud.has_method("show_warning"):
			_hud.call("show_warning", "⚠ Coloca al menos una pieza primero", true)
		return
	if _main_menu and _main_menu.has_method("close"): _main_menu.call("close")
	if _mode_switch_menu: _mode_switch_menu.visible = true

	var report: VehicleValidator.ValidationReport = VehicleValidator.validate(VehicleGraph)
	if report.has_blocking_issues() and _hud and _hud.has_method("show_warning"):
		var parts_warn: Array[String] = []
		if not report.unmounted_gears.is_empty(): parts_warn.append("%d engranaje(s)" % report.unmounted_gears.size())
		if not report.unmounted_wheels.is_empty(): parts_warn.append("%d rueda(s)" % report.unmounted_wheels.size())
		if not report.loose_parts.is_empty(): parts_warn.append("%d pieza(s) suelta(s)" % report.loose_parts.size())
		_hud.call("show_warning", "⚠️ " + " y ".join(parts_warn) + " sin eje: se desprenderán al conducir", false)

	_pending_drive_override = false
	_state = GameState.DRIVE
	if _terrain_build_mode and _terrain_build_mode.has_method("deactivate"): _terrain_build_mode.call("deactivate")
	if _mode_switch_menu and _mode_switch_menu.has_method("set_active_mode"): _mode_switch_menu.call("set_active_mode", GameState.DRIVE)

	var has_world: bool = _terrain_build_mode != null and _terrain_build_mode.has_method("has_generated_world") and _terrain_build_mode.call("has_generated_world")
	SceneSetupWorld.set_generated_world_active(_world_container, _terrain_build_mode, has_world)
	SceneSetupWorld.set_workshop_floor_enabled(self, not has_world)
	var eff_spawn := spawn_position; var yaw := 0.0; var has_custom := false
	if _terrain_build_mode and _terrain_build_mode.has_method("get_vehicle_spawn_transform"):
		var sp: Dictionary = _terrain_build_mode.call("get_vehicle_spawn_transform")
		if sp.get("has_spawn", false):
			has_custom = true; eff_spawn = sp["position"] + Vector3(0.0, 1.6, 0.0); yaw = float(sp.get("yaw_deg", 0.0))
	if not has_custom and has_world and _terrain_build_mode.has_method("get_spawn_height_at"):
		eff_spawn.y = float(_terrain_build_mode.call("get_spawn_height_at", spawn_position.x, spawn_position.z)) + 1.6
	if has_world and _terrain_build_mode and _terrain_build_mode.has_method("bake_voxel_for_drive"):
		_terrain_build_mode.call("bake_voxel_for_drive", eff_spawn)
	if _build_mode: _build_mode.visible = false; _build_mode.process_mode = Node.PROCESS_MODE_DISABLED

	# Agua F4: recordar el spawn para poder devolver el vehículo si cae en agua
	# peligrosa.
	_last_drive_spawn = eff_spawn
	_last_drive_yaw = yaw
	_danger_elapsed = 0.0

	if _vehicle_spawner and _vehicle_spawner.has_method("spawn_from_graph"):
		_vehicle_spawner.call("spawn_from_graph", VehicleGraph, eff_spawn)
		if has_custom and not is_zero_approx(yaw) and _vehicle_spawner.get("vehicle_root") != null:
			(_vehicle_spawner.get("vehicle_root") as Node3D).rotation_degrees.y = yaw
		var target := (_vehicle_spawner.get("chassis") if _vehicle_spawner.get("chassis") != null else _vehicle_spawner.get("vehicle_root")) as Node3D
		if target != null and _camera != null: _cam_ctrl.attach(_camera, target)
		_apply_game_feel_live()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hud: _hud.visible = true
	if _hud and _hud.has_method("set_drive_mode_hints"): _hud.call("set_drive_mode_hints")

func _on_part_selected(part_type: int) -> void:
	_state = GameState.BUILD
	if _build_mode and _build_mode.has_method("select_part_type"): _build_mode.call("select_part_type", part_type)
	if _hud and _hud.has_method("update_selected_piece"): _hud.call("update_selected_piece", part_type)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_catalog_closed() -> void:
	_state = GameState.BUILD
	if _build_mode: _build_mode.process_mode = Node.PROCESS_MODE_INHERIT
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_direction_changed(dir: int) -> void:
	if _hud and _hud.has_method("update_rotation"): _hud.call("update_rotation", dir)

func _on_rotation_mode_changed(active: bool) -> void:
	if _hud and _hud.has_method("set_rotation_active"): _hud.call("set_rotation_active", active)

func _open_save_blueprint() -> void:
	if _state == GameState.DRIVE: return
	_state = GameState.BLUEPRINT
	if _blueprint_dialog and _blueprint_dialog.has_method("open_save"): _blueprint_dialog.call("open_save")

func _open_load_blueprint() -> void:
	if _state == GameState.DRIVE: return
	_state = GameState.BLUEPRINT
	if _blueprint_dialog and _blueprint_dialog.has_method("open_load"): _blueprint_dialog.call("open_load")

func _on_blueprint_dialog_closed() -> void:
	_state = GameState.BUILD
	if _build_mode: _build_mode.process_mode = Node.PROCESS_MODE_INHERIT

func _on_blueprint_loaded(bp_name: String) -> void:
	_state = GameState.BUILD
	if _build_mode and _build_mode.has_method("rebuild_from_graph"): _build_mode.call("rebuild_from_graph")
	print("[SceneSetup] 📦 Plano cargado en escena: %s" % bp_name)

func _on_vehicle_cleared() -> void:
	_state = GameState.BUILD
	if _build_mode and _build_mode.has_method("rebuild_from_graph"): _build_mode.call("rebuild_from_graph")
	print("[SceneSetup] ✨ Vehículo vaciado")

func _clear_vehicle() -> void:
	VehicleGraph.clear()
	_on_vehicle_cleared()

func _process(delta: float) -> void:
	if _state == GameState.MAIN_MENU:
		_cam_ctrl.update_menu_camera(_camera, delta)
		return
	if _state != GameState.DRIVE:
		return
	_cam_ctrl.update_drive_camera(_camera, delta)
	SceneSetupCamera.push_drive_telemetry(_hud, _vehicle_spawner)
	_update_water_danger(delta)

## Agua F4: si el vehículo permanece en `is_dangerous`, se devuelve al spawn.
## El aviso continuo lo pinta el HUD con `water_telemetry_display`.
func _update_water_danger(delta: float) -> void:
	if _vehicle_spawner == null:
		_danger_elapsed = 0.0
		return
	var ctrl: Variant = _vehicle_spawner.get("drive_controller")
	if ctrl == null:
		_danger_elapsed = 0.0
		return
	if not bool(ctrl.get("water_is_dangerous")):
		_danger_elapsed = 0.0
		return
	_danger_elapsed += delta
	if _danger_elapsed < DANGER_RESET_SECONDS:
		return
	_danger_elapsed = 0.0
	_respawn_at_last_spawn()

func _respawn_at_last_spawn() -> void:
	if _vehicle_spawner == null or not _vehicle_spawner.has_method("spawn_from_graph"):
		return
	_vehicle_spawner.call("spawn_from_graph", VehicleGraph, _last_drive_spawn)
	if not is_zero_approx(_last_drive_yaw) and _vehicle_spawner.get("vehicle_root") != null:
		(_vehicle_spawner.get("vehicle_root") as Node3D).rotation_degrees.y = _last_drive_yaw
	var target := (_vehicle_spawner.get("chassis") if _vehicle_spawner.get("chassis") != null else _vehicle_spawner.get("vehicle_root")) as Node3D
	if target != null and _camera != null:
		_cam_ctrl.attach(_camera, target)
	_apply_game_feel_live()
