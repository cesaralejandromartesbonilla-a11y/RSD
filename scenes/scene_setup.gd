## scene_setup.gd
## Orquestador central — máquina de estados BUILD / CATALOG / DRIVE.
## Instancia y conecta: BuildMode, CatalogScreen, HudBuild, VehicleSpawner.
## Adjuntar al nodo raíz "Main" en main.tscn.

class_name SceneSetup
extends Node3D

const VehicleValidator = preload("res://core/vehicle_validator.gd")
const VehicleChecksDialogScript = preload("res://ui/vehicle_checks_dialog.gd")
const ShortcutsDialogScript = preload("res://ui/shortcuts_dialog.gd")
const ModeSwitchMenuScript = preload("res://ui/mode_switch_menu.gd")
const MainMenuScript = preload("res://ui/main_menu.gd")
const TerrainBuildModeScript = preload("res://map_editor/terrain_build_mode.gd")
const RaceTimerHudScript = preload("res://driving/race_timer_hud.gd")

# ─── Estados ───────────────────────────────────────────────────────────────────
enum GameState { BUILD, CATALOG, DRIVE, BLUEPRINT, BUILD_TERRAIN, MAIN_MENU }
var _state: GameState = GameState.MAIN_MENU
var _pending_drive_override: bool = false
var _menu_cam_angle: float = 0.0

# ─── Configuración ─────────────────────────────────────────────────────────────
@export var grid_cell_size: float = 1.0
@export var floor_half_size: float = 22.0
@export var spawn_position:  Vector3 = Vector3(0, 1.5, 0)

# ─── Nodos (se crean / buscan en _ready) ──────────────────────────────────────
var _build_mode:        Node3D  = null   # BuildMode
var _vehicle_spawner:   Node3D  = null   # VehicleSpawner
var _catalog:           Node    = null   # CatalogScreen (CanvasLayer)
var _hud:               Node    = null   # HudBuild     (CanvasLayer)
var _blueprint_dialog:  Node    = null   # BlueprintDialog (CanvasLayer)
var _vehicle_checks_dialog: Node = null  # VehicleChecksDialog (CanvasLayer)
var _shortcuts_dialog:  Node    = null   # ShortcutsDialog (CanvasLayer)
var _mode_switch_menu:  Node    = null   # ModeSwitchMenu (CanvasLayer)
var _main_menu:         Node    = null   # MainMenu (CanvasLayer)
var _terrain_build_mode: Node3D = null   # TerrainBuildMode (Node3D)
var _race_timer_hud = null               # RaceTimerHud (CanvasLayer)
var _world_container:   Node3D  = null   # Contenedor persistente de terreno y carreteras
var _camera:            Camera3D = null

# ─── Cámara en modo conducción (basada en spring_arm_3d.gd) ───────────────────
var _drive_target:       Node3D  = null
var _drive_cam_yaw:      float   = 0.0
var _drive_cam_pitch:    float   = 22.0
var _drive_cam_dist:     float   = 8.0
var _drive_cam_min_dist: float   = 3.5
var _drive_cam_max_dist: float   = 20.0

# ─── Init ──────────────────────────────────────────────────────────────────────
func _ready() -> void:
	_setup_floor()
	_gather_scene_nodes()
	_setup_catalog()
	_setup_hud()
	_setup_blueprint_dialog()
	_setup_vehicle_checks_dialog()
	_setup_shortcuts_dialog()
	_setup_terrain_build_mode()
	_setup_mode_switch_menu()
	_setup_main_menu()
	_connect_signals()
	_enter_main_menu()
	print("[SceneSetup] ✅ Listo — estado: MAIN_MENU")

# ─── Piso ──────────────────────────────────────────────────────────────────────
func _setup_floor() -> void:
	var fb := get_node_or_null("Floor") as StaticBody3D
	if fb == null:
		fb = StaticBody3D.new(); fb.name = "Floor"; add_child(fb)

	var mi := get_node_or_null("Floor/FloorMesh") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new(); mi.name = "FloorMesh"; fb.add_child(mi)
	if mi.mesh == null:
		var pm   := PlaneMesh.new()
		pm.size   = Vector2(floor_half_size * 2.0, floor_half_size * 2.0)
		var mat   := StandardMaterial3D.new()
		mat.albedo_color = Color(0.18, 0.20, 0.18)
		mat.roughness    = 1.0
		# Grid pattern via UV scale
		mat.uv1_scale    = Vector3(floor_half_size * 2.0, floor_half_size * 2.0, 1.0)
		pm.material = mat
		mi.mesh = pm

	var cs := get_node_or_null("Floor/FloorCollision") as CollisionShape3D
	if cs == null:
		cs = CollisionShape3D.new(); cs.name = "FloorCollision"; fb.add_child(cs)
	if cs.shape == null:
		var box  := BoxShape3D.new()
		box.size  = Vector3(floor_half_size * 2.0, 0.1, floor_half_size * 2.0)
		cs.shape    = box
		cs.position = Vector3(0, -0.05, 0)

# ─── Recopilar nodos del .tscn ────────────────────────────────────────────────
func _gather_scene_nodes() -> void:
	_build_mode      = get_node_or_null("BuildMode")      as Node3D
	_vehicle_spawner = get_node_or_null("VehicleSpawner") as Node3D
	_camera          = get_node_or_null("Camera3D")       as Camera3D

	if _build_mode == null:
		push_error("[SceneSetup] Falta nodo 'BuildMode'")
	if _vehicle_spawner == null:
		push_error("[SceneSetup] Falta nodo 'VehicleSpawner'")

# ─── Crear CatalogScreen ───────────────────────────────────────────────────────
func _setup_catalog() -> void:
	var script := load("res://ui/catalog_screen.gd")
	if script == null:
		push_error("[SceneSetup] ui/catalog_screen.gd no encontrado"); return

	var cat: Node = script.new()
	cat.name = "CatalogScreen"
	# Dar referencia al BuildMode para poder pausarlo
	cat.set("build_mode_node", _build_mode)
	add_child(cat)
	_catalog = cat

func _setup_hud() -> void:
	var script := load("res://ui/hud_build.gd")
	if script == null:
		push_warning("[SceneSetup] ui/hud_build.gd no encontrado — HUD omitido"); return
	var hud: Node = script.new()
	hud.name = "HudBuild"
	add_child(hud)
	_hud = hud

func _setup_blueprint_dialog() -> void:
	var script := load("res://ui/blueprint_dialog.gd")
	if script == null:
		push_error("[SceneSetup] ui/blueprint_dialog.gd no encontrado"); return
	var dlg: Node = script.new()
	dlg.name = "BlueprintDialog"
	dlg.call("set_build_mode_node", _build_mode)
	add_child(dlg)
	_blueprint_dialog = dlg

func _setup_vehicle_checks_dialog() -> void:
	_vehicle_checks_dialog = VehicleChecksDialogScript.new()
	_vehicle_checks_dialog.name = "VehicleChecksDialog"
	_vehicle_checks_dialog.set_build_mode(_build_mode)
	add_child(_vehicle_checks_dialog)

func _setup_shortcuts_dialog() -> void:
	_shortcuts_dialog = ShortcutsDialogScript.new()
	_shortcuts_dialog.name = "ShortcutsDialog"
	add_child(_shortcuts_dialog)

func _toggle_vehicle_checks() -> void:
	if _vehicle_checks_dialog != null:
		_vehicle_checks_dialog.toggle_dialog()

func _toggle_shortcuts() -> void:
	if _shortcuts_dialog != null:
		var ctx: String = "drive" if _state == GameState.DRIVE else (
			str(_hud.call("get_active_tool_context")) if (_hud != null and _hud.has_method("get_active_tool_context")) else "build"
		)
		if _shortcuts_dialog.has_method("set_context"):
			_shortcuts_dialog.call("set_context", ctx)
		_shortcuts_dialog.toggle_dialog()

func _setup_mode_switch_menu() -> void:
	_mode_switch_menu = ModeSwitchMenuScript.new()
	_mode_switch_menu.name = "ModeSwitchMenu"
	add_child(_mode_switch_menu)
	_mode_switch_menu.mode_selected.connect(_on_mode_switch_requested)
	if _mode_switch_menu.has_signal("main_menu_requested"):
		_mode_switch_menu.main_menu_requested.connect(_enter_main_menu)
	if _mode_switch_menu.has_signal("fuel_consumption_toggled"):
		_mode_switch_menu.fuel_consumption_toggled.connect(_on_fuel_consumption_toggled)

func _setup_main_menu() -> void:
	_main_menu = MainMenuScript.new()
	_main_menu.name = "MainMenu"
	add_child(_main_menu)
	_main_menu.vehicle_mode_requested.connect(_enter_build)
	_main_menu.terrain_mode_requested.connect(_enter_build_terrain)
	_main_menu.drive_mode_requested.connect(_try_enter_drive)
	_main_menu.fuel_consumption_toggled.connect(_on_fuel_consumption_toggled)
	_main_menu.quit_requested.connect(func() -> void: get_tree().quit())

func _on_fuel_consumption_toggled(enabled: bool) -> void:
	var vg := get_node_or_null("/root/VehicleGraph")
	if vg != null and "fuel_consumption_enabled" in vg:
		vg.set("fuel_consumption_enabled", enabled)
	if _vehicle_spawner != null and _vehicle_spawner.get("drive_controller") != null:
		var dc = _vehicle_spawner.get("drive_controller")
		if dc != null and "fuel_consumption_enabled" in dc:
			dc.set("fuel_consumption_enabled", enabled)
	if _mode_switch_menu != null and _mode_switch_menu.has_method("set_fuel_consumption_enabled"):
		_mode_switch_menu.call("set_fuel_consumption_enabled", enabled)
	if _main_menu != null and _main_menu.has_method("set_fuel_consumption_enabled"):
		_main_menu.call("set_fuel_consumption_enabled", enabled)

func _setup_terrain_build_mode() -> void:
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
	if _race_timer_hud == null:
		_race_timer_hud = RaceTimerHudScript.new()
		_race_timer_hud.name = "RaceTimerHud"
		add_child(_race_timer_hud)
	if _terrain_build_mode.has_method("set_voxel_mode_enabled"):
		_terrain_build_mode.call("set_voxel_mode_enabled", true)

func _on_world_state_changed(has_terrain: bool, _has_roads: bool) -> void:
	if _state == GameState.BUILD_TERRAIN:
		_set_workshop_floor_enabled(not has_terrain)
		_set_generated_world_active(true)

func _set_workshop_floor_enabled(enabled: bool) -> void:
	var fb := get_node_or_null("Floor") as StaticBody3D
	if fb:
		fb.visible = enabled
	var cs := get_node_or_null("Floor/FloorCollision") as CollisionShape3D
	if cs:
		cs.disabled = not enabled

func _set_generated_world_active(active: bool) -> void:
	if _world_container:
		_world_container.visible = active
		_world_container.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
		_set_subtree_collisions(_world_container, active)
	if _terrain_build_mode and _terrain_build_mode.has_method("get_chunk_manager"):
		var cm = _terrain_build_mode.call("get_chunk_manager")
		if cm and cm.has_method("set_collision_enabled"):
			cm.call("set_collision_enabled", active)

func _set_subtree_collisions(node: Node, enabled: bool) -> void:
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = not enabled
	for ch in node.get_children():
		_set_subtree_collisions(ch, enabled)

func _on_mode_switch_requested(target_mode: int) -> void:
	match target_mode:
		GameState.BUILD:
			_enter_build()
		GameState.BUILD_TERRAIN:
			_enter_build_terrain()
		GameState.DRIVE:
			_try_enter_drive()

# ─── Conectar señales ─────────────────────────────────────────────────────────
func _connect_signals() -> void:
	# Catálogo → selección de pieza
	if _catalog and _catalog.has_signal("part_selected"):
		_catalog.part_selected.connect(_on_part_selected)

	# Catálogo → cerrado sin selección (restablece estado a BUILD)
	if _catalog and _catalog.has_signal("catalog_closed"):
		_catalog.catalog_closed.connect(_on_catalog_closed)

	# BuildMode → dirección rotada
	if _build_mode and _build_mode.has_signal("direction_changed"):
		_build_mode.direction_changed.connect(_on_direction_changed)

	# BuildMode → modo rotación activo (R presionado / soltado)
	if _build_mode and _build_mode.has_signal("rotation_mode_changed"):
		_build_mode.rotation_mode_changed.connect(_on_rotation_mode_changed)

	# HudBuild hotbar → selección de pieza con clic
	if _hud and _hud.has_signal("hotbar_selected"):
		_hud.hotbar_selected.connect(_on_part_selected)

	# HudBuild botones de catálogo, guardar y cargar planos
	if _hud and _hud.has_signal("open_catalog_requested"):
		_hud.open_catalog_requested.connect(_enter_catalog)
	if _hud and _hud.has_signal("open_save_requested"):
		_hud.open_save_requested.connect(_open_save_blueprint)
	if _hud and _hud.has_signal("open_load_requested"):
		_hud.open_load_requested.connect(_open_load_blueprint)

	# BlueprintDialog señales
	if _blueprint_dialog:
		if _blueprint_dialog.has_signal("blueprint_loaded"):
			_blueprint_dialog.blueprint_loaded.connect(_on_blueprint_loaded)
		if _blueprint_dialog.has_signal("vehicle_cleared"):
			_blueprint_dialog.vehicle_cleared.connect(_on_vehicle_cleared)
		if _blueprint_dialog.has_signal("dialog_closed"):
			_blueprint_dialog.dialog_closed.connect(_on_blueprint_dialog_closed)

	# BuildMode → actualización del tren motriz
	if _build_mode and _build_mode.has_signal("powertrain_updated"):
		_build_mode.powertrain_updated.connect(func(summary: String, ratio: float):
			if _hud and _hud.has_method("update_powertrain_status"):
				_hud.call("update_powertrain_status", summary, ratio)
		)

	# BuildMode hotbar slot selected (via teclas 1..8)
	if _build_mode and _build_mode.has_signal("hotbar_slot_selected"):
		_build_mode.hotbar_slot_selected.connect(func(slot_idx: int, part_type: int):
			if _hud and _hud.has_method("select_hotbar_slot"):
				_hud.call("select_hotbar_slot", slot_idx)
			_on_part_selected(part_type)
		)

	# BuildMode → cambio de submodo (BUILD / EXTENDER / CHISEL)
	if _build_mode and _build_mode.has_signal("submode_changed"):
		_build_mode.submode_changed.connect(func(mode: int, mode_name: String):
			if _hud and _hud.has_method("set_submode"):
				_hud.call("set_submode", mode, mode_name)
		)

	# BuildMode → acciones de historial (Deshacer / Rehacer / Notificaciones)
	if _build_mode and _build_mode.has_signal("history_action"):
		_build_mode.history_action.connect(func(desc: String):
			if _hud and _hud.has_method("show_history_action"):
				_hud.call("show_history_action", desc)
		)

	# BuildMode → Modo Espejo, Hotbar Dual y Catálogo
	if _build_mode and _build_mode.has_signal("mirror_mode_changed"):
		_build_mode.mirror_mode_changed.connect(func(active: bool):
			if _hud and _hud.has_method("set_mirror_mode_active"):
				_hud.call("set_mirror_mode_active", active)
		)
	if _build_mode and _build_mode.has_signal("hotbar_mode_changed"):
		_build_mode.hotbar_mode_changed.connect(func(mode: int):
			if _hud and _hud.has_method("set_hotbar_mode"):
				_hud.call("set_hotbar_mode", mode)
		)
	if _build_mode and _build_mode.has_signal("open_catalog_requested"):
		_build_mode.open_catalog_requested.connect(_enter_catalog)

	# HudBuild → peticiones de cambio de submodo o historial desde UI
	if _hud and _hud.has_signal("submode_selected"):
		_hud.submode_selected.connect(func(mode: int):
			if _build_mode and _build_mode.has_method("set_submode"):
				_build_mode.call("set_submode", mode)
		)
	if _hud and _hud.has_signal("undo_requested"):
		_hud.undo_requested.connect(func():
			if _build_mode and _build_mode.has_method("undo"):
				_build_mode.call("undo")
		)
	if _hud and _hud.has_signal("redo_requested"):
		_hud.redo_requested.connect(func():
			if _build_mode and _build_mode.has_method("redo"):
				_build_mode.call("redo")
		)
	if _hud and _hud.has_signal("wind_tunnel_toggled"):
		_hud.wind_tunnel_toggled.connect(func():
			if _build_mode and _build_mode.has_method("toggle_wind_tunnel"):
				_build_mode.call("toggle_wind_tunnel")
		)
	if _hud and _hud.has_signal("mirror_toggled"):
		_hud.mirror_toggled.connect(func():
			if _build_mode and _build_mode.has_method("toggle_mirror_mode"):
				_build_mode.call("toggle_mirror_mode")
		)
	if _hud and _hud.has_signal("rotate_requested"):
		_hud.rotate_requested.connect(func():
			if _build_mode and _build_mode.has_method("cycle_direction"):
				_build_mode.call("cycle_direction")
		)
	if _hud and _hud.has_signal("hotbar_mode_toggled"):
		_hud.hotbar_mode_toggled.connect(func():
			if _build_mode and _build_mode.has_method("toggle_hotbar_mode"):
				_build_mode.call("toggle_hotbar_mode")
		)
	if _hud and _hud.has_signal("focus_requested"):
		_hud.focus_requested.connect(func():
			if _build_mode and _build_mode.has_method("focus_camera_on_vehicle"):
				_build_mode.call("focus_camera_on_vehicle")
		)

	# HudBuild & BuildMode → Chequeos de Vehículo [X] y Atajos [F1]
	if _hud and _hud.has_signal("vehicle_checks_requested"):
		_hud.vehicle_checks_requested.connect(_toggle_vehicle_checks)
	if _hud and _hud.has_signal("shortcuts_requested"):
		_hud.shortcuts_requested.connect(_toggle_shortcuts)
	if _build_mode and _build_mode.has_signal("checks_dialog_requested"):
		_build_mode.checks_dialog_requested.connect(_toggle_vehicle_checks)
	if _build_mode and _build_mode.has_signal("shortcuts_dialog_requested"):
		_build_mode.shortcuts_dialog_requested.connect(_toggle_shortcuts)

# ─── Input global ─────────────────────────────────────────────────────────────
func _input(event: InputEvent) -> void:
	# Atajos de guardado y carga de planos (Ctrl+S / Ctrl+L / Ctrl+N) y Deshacer/Rehacer (Alt+Z / Alt+Y)
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if not ke.alt_pressed and not ke.ctrl_pressed:
			if ke.keycode == KEY_X and _state == GameState.BUILD:
				get_viewport().set_input_as_handled()
				_toggle_vehicle_checks()
				return
			elif ke.keycode == KEY_F1:
				get_viewport().set_input_as_handled()
				if _state == GameState.BUILD_TERRAIN and _terrain_build_mode and _terrain_build_mode.has_method("toggle_shortcuts_panel"):
					_terrain_build_mode.call("toggle_shortcuts_panel")
				else:
					_toggle_shortcuts()
				return
			elif ke.keycode == KEY_F5:
				get_viewport().set_input_as_handled()
				if _state == GameState.BUILD:
					_enter_build_terrain()
				elif _state == GameState.BUILD_TERRAIN:
					_enter_build()
				elif _state == GameState.DRIVE:
					_enter_build()
				return

		if ke.alt_pressed and _state == GameState.BUILD:
			if ke.keycode == KEY_Z:
				get_viewport().set_input_as_handled()
				if _build_mode and _build_mode.has_method("undo"):
					_build_mode.call("undo")
				return
			elif ke.keycode == KEY_Y:
				get_viewport().set_input_as_handled()
				if _build_mode and _build_mode.has_method("redo"):
					_build_mode.call("redo")
				return

		if ke.ctrl_pressed:
			if ke.keycode == KEY_S:
				get_viewport().set_input_as_handled()
				if _state == GameState.BUILD_TERRAIN and _terrain_build_mode:
					_terrain_build_mode.call("open_save_dialog")
				else:
					_open_save_blueprint()
				return
			elif ke.keycode == KEY_L:
				get_viewport().set_input_as_handled()
				if _state == GameState.BUILD_TERRAIN and _terrain_build_mode:
					_terrain_build_mode.call("open_load_dialog")
				else:
					_open_load_blueprint()
				return
			elif ke.keycode == KEY_N:
				get_viewport().set_input_as_handled()
				_clear_vehicle()
				return

	# Tab interceptado aquí solo en BUILD/CATALOG para no bloquear herramientas de BUILD_TERRAIN
	if event.is_action_pressed("open_catalog") and (_state == GameState.BUILD or _state == GameState.CATALOG):
		get_viewport().set_input_as_handled()
		match _state:
			GameState.BUILD:
				_enter_catalog()
			GameState.CATALOG:
				# Tab mientras el catálogo está abierto → cerrar
				if _catalog and _catalog.has_method("close"):
					_catalog.call("close")   # close() emitirá catalog_closed → _on_catalog_closed
	elif event.is_action_pressed("toggle_build_drive"):
		get_viewport().set_input_as_handled()
		match _state:
			GameState.BUILD, GameState.BUILD_TERRAIN:
				_try_enter_drive()
			GameState.DRIVE:
				_enter_build()

	# Control de cámara orbital libre en modo DRIVE (Right click o Middle click drag + rueda zoom)
	if _state == GameState.DRIVE:
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
				_drive_cam_yaw -= mm.relative.x * 0.35
				_drive_cam_pitch = clampf(_drive_cam_pitch - mm.relative.y * 0.35, -15.0, 75.0)
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				_drive_cam_dist = clampf(_drive_cam_dist - 0.6, _drive_cam_min_dist, _drive_cam_max_dist)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				_drive_cam_dist = clampf(_drive_cam_dist + 0.6, _drive_cam_min_dist, _drive_cam_max_dist)

# ─── Transiciones de estado ───────────────────────────────────────────────────
func _enter_main_menu() -> void:
	_cleanup_all_spawned_resources()
	if _vehicle_checks_dialog != null and _vehicle_checks_dialog.visible:
		_vehicle_checks_dialog.close()
	if _shortcuts_dialog != null and _shortcuts_dialog.visible:
		_shortcuts_dialog.close()
	if _catalog != null and _catalog.has_method("close") and _catalog.visible:
		_catalog.call("close")
	_state = GameState.MAIN_MENU
	_pending_drive_override = false
	_drive_target = null
	if _terrain_build_mode and _terrain_build_mode.has_method("deactivate"):
		_terrain_build_mode.call("deactivate")
	if _vehicle_spawner and _vehicle_spawner.has_method("despawn"):
		_vehicle_spawner.call("despawn")
	if _build_mode:
		_build_mode.visible = false
		_build_mode.process_mode = Node.PROCESS_MODE_DISABLED
	if _hud:
		_hud.visible = false
	if _race_timer_hud:
		_race_timer_hud.reset_and_hide()
	if _mode_switch_menu:
		_mode_switch_menu.visible = false
	_set_generated_world_active(false)
	_set_workshop_floor_enabled(true)
	if _main_menu and _main_menu.has_method("open"):
		_main_menu.call("open")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _enter_build() -> void:
	if _main_menu and _main_menu.has_method("close"):
		_main_menu.call("close")
	if _mode_switch_menu:
		_mode_switch_menu.visible = true
	_cleanup_all_spawned_resources()
	_state = GameState.BUILD
	_pending_drive_override = false
	_drive_target = null   # detener el seguimiento de cámara
	if _terrain_build_mode and _terrain_build_mode.has_method("deactivate"):
		_terrain_build_mode.call("deactivate")
	var has_custom_spawn := false
	var workshop_pos := Vector3.ZERO
	var workshop_yaw := 0.0
	if _terrain_build_mode and _terrain_build_mode.has_method("get_vehicle_spawn_transform"):
		var sp_info: Dictionary = _terrain_build_mode.call("get_vehicle_spawn_transform")
		if sp_info.get("has_spawn", false):
			has_custom_spawn = true
			workshop_pos = sp_info["position"] + Vector3(0.0, 0.35, 0.0)
			workshop_yaw = float(sp_info.get("yaw_deg", 0.0))
	_set_generated_world_active(has_custom_spawn)
	_set_workshop_floor_enabled(not has_custom_spawn)
	if has_custom_spawn and _terrain_build_mode and _terrain_build_mode.has_method("bake_voxel_for_drive"):
		_terrain_build_mode.call("bake_voxel_for_drive", workshop_pos)
	if _mode_switch_menu and _mode_switch_menu.has_method("set_active_mode"):
		_mode_switch_menu.call("set_active_mode", GameState.BUILD)
	if _build_mode:
		_build_mode.visible      = true
		_build_mode.process_mode = Node.PROCESS_MODE_INHERIT
		if _build_mode.has_method("set_workshop_origin"):
			_build_mode.call("set_workshop_origin", workshop_pos, workshop_yaw)
		elif _build_mode.has_method("_apply_camera"):
			_build_mode.call("_apply_camera")
		if _build_mode.has_method("recalculate_powertrain"):
			_build_mode.call("recalculate_powertrain")
	# Despawnear vehículo si estábamos conduciendo
	if _vehicle_spawner and _vehicle_spawner.has_method("despawn"):
		_vehicle_spawner.call("despawn")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hud and _hud.has_method("set_build_mode_hints"):
		_hud.call("set_build_mode_hints")
	if _hud:
		_hud.visible = true

func _enter_build_terrain() -> void:
	if _main_menu and _main_menu.has_method("close"):
		_main_menu.call("close")
	if _mode_switch_menu:
		_mode_switch_menu.visible = true
	_cleanup_all_spawned_resources()
	if _vehicle_checks_dialog != null and _vehicle_checks_dialog.visible:
		_vehicle_checks_dialog.close()
	if _shortcuts_dialog != null and _shortcuts_dialog.visible:
		_shortcuts_dialog.close()
	_state = GameState.BUILD_TERRAIN
	_pending_drive_override = false
	_drive_target = null

	if _vehicle_spawner and _vehicle_spawner.has_method("despawn"):
		_vehicle_spawner.call("despawn")

	# Desactivar Taller de Vehículos mientras editamos terreno
	if _build_mode:
		_build_mode.visible      = false
		_build_mode.process_mode = Node.PROCESS_MODE_DISABLED

	if _hud:
		_hud.visible = false

	if _terrain_build_mode and _terrain_build_mode.has_method("activate"):
		_terrain_build_mode.call("activate")
	if _race_timer_hud:
		_race_timer_hud.reset_and_hide()
	var has_terrain: bool = _terrain_build_mode != null and _terrain_build_mode.has_method("has_generated_terrain") and _terrain_build_mode.call("has_generated_terrain")
	_set_generated_world_active(true)
	_set_workshop_floor_enabled(not has_terrain)

	if _mode_switch_menu and _mode_switch_menu.has_method("set_active_mode"):
		_mode_switch_menu.call("set_active_mode", GameState.BUILD_TERRAIN)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("[SceneSetup] 🗺️ Entrando en Modo Editor de Terreno y Carreteras")

func _enter_catalog() -> void:
	# Solo se puede abrir desde BUILD
	if _state != GameState.BUILD:
		return
	if _vehicle_checks_dialog != null and _vehicle_checks_dialog.visible:
		_vehicle_checks_dialog.close()
	if _shortcuts_dialog != null and _shortcuts_dialog.visible:
		_shortcuts_dialog.close()
	_pending_drive_override = false
	_state = GameState.CATALOG
	if _catalog and _catalog.has_method("open"):
		_catalog.call("open")

func _try_enter_drive() -> void:
	_cleanup_all_spawned_resources()
	if _vehicle_checks_dialog != null and _vehicle_checks_dialog.visible:
		_vehicle_checks_dialog.close()
	if _shortcuts_dialog != null and _shortcuts_dialog.visible:
		_shortcuts_dialog.close()
	if not VehicleGraph.is_valid():
		push_warning("[SceneSetup] Vehículo vacío — no se puede conducir")
		if _state == GameState.MAIN_MENU:
			_enter_build()
			if _hud and _hud.has_method("show_warning"):
				_hud.call("show_warning", "⚠ Coloca al menos una pieza primero", true)
		elif _state == GameState.BUILD_TERRAIN:
			if _terrain_build_mode and _terrain_build_mode.get("_hud"):
				_terrain_build_mode.get("_hud").call("set_info_text", "⚠️ Construye un vehículo en el Taller [F1] primero antes de conducir")
			if _mode_switch_menu and _mode_switch_menu.has_method("set_active_mode"):
				_mode_switch_menu.call("set_active_mode", GameState.BUILD_TERRAIN)
		elif _hud and _hud.has_method("show_warning"):
			_hud.call("show_warning", "⚠ Coloca al menos una pieza primero", true)
		return
	if _main_menu and _main_menu.has_method("close"):
		_main_menu.call("close")
	if _mode_switch_menu:
		_mode_switch_menu.visible = true

	# Etapa previa a liberar el vehículo ("déjame fallar y repetir"):
	# Si hay engranajes o ruedas sin eje, o piezas sueltas, advertimos pero NO podamos ni bloqueamos.
	# Se convierten automáticamente en islas físicas independientes que se desprenden al conducir.
	var report: VehicleValidator.ValidationReport = VehicleValidator.validate(VehicleGraph)
	if report.has_blocking_issues():
		var parts_warn: Array[String] = []
		if not report.unmounted_gears.is_empty():
			parts_warn.append("%d engranaje(s)" % report.unmounted_gears.size())
		if not report.unmounted_wheels.is_empty():
			parts_warn.append("%d rueda(s)" % report.unmounted_wheels.size())
		if not report.loose_parts.is_empty():
			parts_warn.append("%d pieza(s) suelta(s)" % report.loose_parts.size())
		var summary: String = "⚠️ " + " y ".join(parts_warn) + " sin eje: se desprenderán al conducir"
		if _hud and _hud.has_method("show_warning"):
			_hud.call("show_warning", summary, false)

	_pending_drive_override = false
	_state = GameState.DRIVE

	if _terrain_build_mode and _terrain_build_mode.has_method("deactivate"):
		_terrain_build_mode.call("deactivate")
	if _mode_switch_menu and _mode_switch_menu.has_method("set_active_mode"):
		_mode_switch_menu.call("set_active_mode", GameState.DRIVE)

	var has_world: bool = _terrain_build_mode != null and _terrain_build_mode.has_method("has_generated_world") and _terrain_build_mode.call("has_generated_world")
	_set_generated_world_active(has_world)
	_set_workshop_floor_enabled(not has_world)
	var effective_spawn := spawn_position
	var custom_spawn_yaw := 0.0
	var has_custom_spawn := false
	if _terrain_build_mode and _terrain_build_mode.has_method("get_vehicle_spawn_transform"):
		var sp_info: Dictionary = _terrain_build_mode.call("get_vehicle_spawn_transform")
		if sp_info.get("has_spawn", false):
			has_custom_spawn = true
			effective_spawn = sp_info["position"] + Vector3(0.0, 1.6, 0.0)
			custom_spawn_yaw = float(sp_info.get("yaw_deg", 0.0))
	if not has_custom_spawn and has_world and _terrain_build_mode.has_method("get_spawn_height_at"):
		effective_spawn.y = float(_terrain_build_mode.call("get_spawn_height_at", spawn_position.x, spawn_position.z)) + 1.6
	if has_world and _terrain_build_mode and _terrain_build_mode.has_method("bake_voxel_for_drive"):
		_terrain_build_mode.call("bake_voxel_for_drive", effective_spawn)

	# Ocultar el BuildMode (bloques estáticos) mientras conducimos
	if _build_mode:
		_build_mode.visible      = false
		_build_mode.process_mode = Node.PROCESS_MODE_DISABLED

	# Spawnear el vehículo físico articulado
	if _vehicle_spawner and _vehicle_spawner.has_method("spawn_from_graph"):
		_vehicle_spawner.call("spawn_from_graph", VehicleGraph, effective_spawn)
		if has_custom_spawn and not is_zero_approx(custom_spawn_yaw) and _vehicle_spawner.get("vehicle_root") != null:
			(_vehicle_spawner.get("vehicle_root") as Node3D).rotation_degrees.y = custom_spawn_yaw
		var target: Node3D = null
		if _vehicle_spawner.get("chassis") != null:
			target = _vehicle_spawner.get("chassis") as Node3D
		elif _vehicle_spawner.get("vehicle_root") != null:
			target = _vehicle_spawner.get("vehicle_root") as Node3D

		if target != null and _camera != null:
			_attach_drive_camera(target)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hud:
		_hud.visible = true
	if _hud and _hud.has_method("set_drive_mode_hints"):
		_hud.call("set_drive_mode_hints")

# ─── Callbacks de señales ─────────────────────────────────────────────────────
func _on_part_selected(part_type: int) -> void:
	# El catálogo ya se cierra a sí mismo antes de emitir
	_state = GameState.BUILD
	if _build_mode and _build_mode.has_method("select_part_type"):
		_build_mode.call("select_part_type", part_type)
	if _hud and _hud.has_method("update_selected_piece"):
		_hud.call("update_selected_piece", part_type)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_catalog_closed() -> void:
	## Catálogo cerrado sin seleccionar pieza — volver a BUILD.
	_state = GameState.BUILD
	# Reactivar BuildMode por si catalog.close() no lo hizo
	if _build_mode:
		_build_mode.process_mode = Node.PROCESS_MODE_INHERIT
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_direction_changed(dir: int) -> void:
	if _hud and _hud.has_method("update_rotation"):
		_hud.call("update_rotation", dir)

func _on_rotation_mode_changed(active: bool) -> void:
	if _hud and _hud.has_method("set_rotation_active"):
		_hud.call("set_rotation_active", active)

# ─── Callbacks de Blueprint Dialog ────────────────────────────────────────────
func _open_save_blueprint() -> void:
	if _state == GameState.DRIVE:
		return
	_state = GameState.BLUEPRINT
	if _blueprint_dialog and _blueprint_dialog.has_method("open_save"):
		_blueprint_dialog.call("open_save")

func _open_load_blueprint() -> void:
	if _state == GameState.DRIVE:
		return
	_state = GameState.BLUEPRINT
	if _blueprint_dialog and _blueprint_dialog.has_method("open_load"):
		_blueprint_dialog.call("open_load")

func _on_blueprint_dialog_closed() -> void:
	_state = GameState.BUILD
	if _build_mode:
		_build_mode.process_mode = Node.PROCESS_MODE_INHERIT

func _on_blueprint_loaded(bp_name: String) -> void:
	_state = GameState.BUILD
	if _build_mode and _build_mode.has_method("rebuild_from_graph"):
		_build_mode.call("rebuild_from_graph")
	print("[SceneSetup] 📦 Plano cargado en escena: %s" % bp_name)

func _on_vehicle_cleared() -> void:
	_state = GameState.BUILD
	if _build_mode and _build_mode.has_method("rebuild_from_graph"):
		_build_mode.call("rebuild_from_graph")
	print("[SceneSetup] ✨ Vehículo vaciado")

func _clear_vehicle() -> void:
	VehicleGraph.clear()
	_on_vehicle_cleared()

# ─── Cámara en modo conducción ────────────────────────────────────────────────
func _attach_drive_camera(target: Node3D) -> void:
	_drive_target = target
	_drive_cam_yaw = 0.0
	_drive_cam_pitch = 22.0
	_drive_cam_dist = 8.0
	if _camera != null and _drive_target != null:
		var target_pos := _drive_target.global_position + Vector3(0.0, 0.8, 0.0)
		_camera.global_position = target_pos + Vector3(0.0, 3.0, 7.0)
		_camera.look_at(target_pos, Vector3.UP)

func _process(delta: float) -> void:
	if _state == GameState.MAIN_MENU:
		if _camera != null:
			_menu_cam_angle += delta * 0.14
			_camera.global_position = Vector3(sin(_menu_cam_angle) * 14.0, 7.5, cos(_menu_cam_angle) * 14.0)
			_camera.look_at(Vector3(0.0, 0.8, 0.0), Vector3.UP)
		return
	if _state != GameState.DRIVE or _drive_target == null or _camera == null:
		return
	var target_pos := _drive_target.global_position + Vector3(0.0, 0.8, 0.0)
	var yaw_rad := deg_to_rad(_drive_cam_yaw)
	var pitch_rad := deg_to_rad(_drive_cam_pitch)
	var offset := Vector3(
		_drive_cam_dist * cos(pitch_rad) * sin(yaw_rad),
		_drive_cam_dist * sin(pitch_rad),
		_drive_cam_dist * cos(pitch_rad) * cos(yaw_rad)
	)
	var goal := target_pos + offset
	_camera.global_position = _camera.global_position.lerp(goal, delta * 8.0)
	_camera.look_at(target_pos, Vector3.UP)

	# Telemetría de conducción en HUD (Ratio de engranajes, RPM, Torque, Velocidad, Régimen, Dirección y Aerodinámica)
	if _hud and _vehicle_spawner:
		var ctrl: Variant = _vehicle_spawner.get("drive_controller")
		if ctrl != null and _hud.has_method("update_drive_telemetry"):
			_hud.call(
				"update_drive_telemetry",
				ctrl.get("gear_ratio_display"),
				ctrl.get("current_rpm"),
				ctrl.get("current_torque"),
				ctrl.get("speed_kmh"),
				ctrl.get("power_band_desc"),
				ctrl.get("steer_angle_display"),
				ctrl.get("aero_telemetry_display"),
				ctrl.get("surface_telemetry_display")
			)

## Limpieza total y absoluta de todos los recursos generados sueltos al alternar entre modos
func _cleanup_all_spawned_resources() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	# 1. Liberar todos los nodos registrados en el grupo oficial "pickable_items"
	var items: Array[Node] = get_tree().get_nodes_in_group("pickable_items")
	for item in items:
		if is_instance_valid(item):
			item.queue_free()

	# 2. Barrido recursivo de seguridad por el árbol de la escena activa
	var root: Node = get_tree().current_scene if get_tree().current_scene != null else self
	_recursive_cleanup_resources(root)

func _recursive_cleanup_resources(node: Node) -> void:
	if not is_instance_valid(node):
		return
	for child in node.get_children():
		if is_instance_valid(child):
			if child is PickableItem or child.has_meta("item_data") or (child is RigidBody3D and "data" in child and child.get("data") != null and child.get("data") is ItemData):
				child.queue_free()
			else:
				_recursive_cleanup_resources(child)
