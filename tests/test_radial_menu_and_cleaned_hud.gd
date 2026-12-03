## test_radial_menu_and_cleaned_hud.gd
## Test suite para la Actualización de HUD & Rueda Radial de 6 Ejes [R],
## Panel de Chequeos del Vehículo [X] y Panel de Atajos [F1].

extends SceneTree

const RadialMenuScript = preload("res://ui/radial_orientation_menu.gd")
const VehicleChecksScript = preload("res://ui/vehicle_checks_dialog.gd")
const ShortcutsDialogScript = preload("res://ui/shortcuts_dialog.gd")
const HudBuildScript = preload("res://ui/hud_build.gd")
const BuildModeScript = preload("res://building/build_mode.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartEnums = preload("res://core/part_enums.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: HUD Limpio, Menú Radial [R], Chequeos [X] y Atajos [F1] ===")

	_test_radial_orientation_menu_referential_sectors()
	_test_referential_3d_rotation_reachability()
	_test_radial_menu_open_select_and_roll()
	_test_vehicle_checks_dialog_and_refresh()
	_test_shortcuts_dialog()
	_test_hud_build_cleaned_layout_and_signals()
	_test_build_mode_radial_integration_and_shortcuts()

	print("\n=== Todos los tests de HUD, Menú Radial, Chequeos y Atajos pasaron con éxito (100%) ✅ ===\n")
	quit(0)

func _test_radial_orientation_menu_referential_sectors() -> void:
	print("\n[1] Verificando sectores de rotación referencial 3D (3 ejes x 2 sentidos)...")
	var menu: Control = RadialMenuScript.new()
	assert(menu.SECTORS_DATA.size() == 6, "La rueda debe tener exactamente 6 sectores espaciales")

	# Verificar que cubra Pitch (Up/Down), Yaw (Right/Left), Roll (CW/CCW)
	var actions_found := {}
	for s in menu.SECTORS_DATA:
		actions_found[s["action"]] = true

	assert(actions_found.has(PartConfig.ReferentialRotationAction.PITCH_UP), "Falta acción PITCH_UP")
	assert(actions_found.has(PartConfig.ReferentialRotationAction.PITCH_DOWN), "Falta acción PITCH_DOWN")
	assert(actions_found.has(PartConfig.ReferentialRotationAction.YAW_RIGHT), "Falta acción YAW_RIGHT")
	assert(actions_found.has(PartConfig.ReferentialRotationAction.YAW_LEFT), "Falta acción YAW_LEFT")
	assert(actions_found.has(PartConfig.ReferentialRotationAction.ROLL_CW), "Falta acción ROLL_CW")
	assert(actions_found.has(PartConfig.ReferentialRotationAction.ROLL_CCW), "Falta acción ROLL_CCW")

	# Probar mapeo angular continuo _find_sector_for_angle
	var idx_up: int = menu._find_sector_for_angle(-90.0)
	assert(menu.SECTORS_DATA[idx_up]["action"] == PartConfig.ReferentialRotationAction.PITCH_UP, "Ángulo -90° debe ser PITCH_UP")

	var idx_roll_cw: int = menu._find_sector_for_angle(-30.0)
	assert(menu.SECTORS_DATA[idx_roll_cw]["action"] == PartConfig.ReferentialRotationAction.ROLL_CW, "Ángulo -30° debe ser ROLL_CW")

	var idx_yaw_r: int = menu._find_sector_for_angle(30.0)
	assert(menu.SECTORS_DATA[idx_yaw_r]["action"] == PartConfig.ReferentialRotationAction.YAW_RIGHT, "Ángulo +30° debe ser YAW_RIGHT")

	var idx_down: int = menu._find_sector_for_angle(90.0)
	assert(menu.SECTORS_DATA[idx_down]["action"] == PartConfig.ReferentialRotationAction.PITCH_DOWN, "Ángulo +90° debe ser PITCH_DOWN")

	var idx_yaw_l: int = menu._find_sector_for_angle(150.0)
	assert(menu.SECTORS_DATA[idx_yaw_l]["action"] == PartConfig.ReferentialRotationAction.YAW_LEFT, "Ángulo +150° debe ser YAW_LEFT")

	var idx_roll_ccw: int = menu._find_sector_for_angle(-150.0)
	assert(menu.SECTORS_DATA[idx_roll_ccw]["action"] == PartConfig.ReferentialRotationAction.ROLL_CCW, "Ángulo -150° debe ser ROLL_CCW")

	print("   ✅ Sectores referenciales en 3 ejes verificados con éxito")

func _test_referential_3d_rotation_reachability() -> void:
	print("\n[2] Verificando que cualquier cara puede orientarse en las 6 direcciones (rotación referencial)...")
	# 1. Comprobar que Pitch Up desde NORTH (+Z) inclina la cara hacia UP (+Y)
	var step1: Vector2i = PartConfig.rotate_referential(0, 0, PartConfig.ReferentialRotationAction.PITCH_UP)
	assert(step1.x == PartEnums.PartDirection.UP, "Paso 1: Cabeceo hacia arriba debe orientar hacia UP")

	# 2. Comprobar que otro Pitch Up inclina hacia SOUTH (-Z)
	var step2: Vector2i = PartConfig.rotate_referential(step1.x, step1.y, PartConfig.ReferentialRotationAction.PITCH_UP)
	assert(step2.x == PartEnums.PartDirection.SOUTH, "Paso 2: Segundo cabeceo debe orientar hacia SOUTH")

	# 3. Comprobar que otro Pitch Up inclina hacia DOWN (-Y)
	var step3: Vector2i = PartConfig.rotate_referential(step2.x, step2.y, PartConfig.ReferentialRotationAction.PITCH_UP)
	assert(step3.x == PartEnums.PartDirection.DOWN, "Paso 3: Tercer cabeceo debe orientar hacia DOWN")

	# 4. Comprobar que otro Pitch Up regresa a NORTH (+Z)
	var step4: Vector2i = PartConfig.rotate_referential(step3.x, step3.y, PartConfig.ReferentialRotationAction.PITCH_UP)
	assert(step4.x == PartEnums.PartDirection.NORTH, "Paso 4: Cuarto cabeceo debe cerrar el ciclo en NORTH")

	# 5. Comprobar transitividad completa de las 24 orientaciones en 3D
	var visited := {}
	var queue := [Vector2i(0, 0)]
	visited[Vector2i(0, 0)] = true
	while not queue.is_empty():
		var curr: Vector2i = queue.pop_front()
		for a in range(6):
			var nxt: Vector2i = PartConfig.rotate_referential(curr.x, curr.y, a)
			if not visited.has(nxt):
				visited[nxt] = true
				queue.push_back(nxt)

	assert(visited.size() == 24, "Debe ser posible alcanzar exactamente las 24 orientaciones 3D")
	print("   ✅ Alcance del grupo ortogonal 3D verificado (24/24 orientaciones accesibles)")

func _test_radial_menu_open_select_and_roll() -> void:
	print("\n[3] Verificando apertura, hover y confirmación incremental...")
	var menu: Control = RadialMenuScript.new()
	var center_pos := Vector2(400, 300)
	menu.open_menu(center_pos, PartEnums.PartDirection.NORTH, 0)

	assert(menu.is_menu_open() == true, "Menú radial debe estar abierto")
	assert(menu.visible == true, "Menú radial debe ser visible")

	# 1. Hover en sector Arriba (PITCH_UP)
	menu._update_hover(center_pos + Vector2(0, -85))
	assert(menu.hovered_sector >= 0, "Debe detectar hover en sector superior")
	assert(menu.SECTORS_DATA[menu.hovered_sector]["action"] == PartConfig.ReferentialRotationAction.PITCH_UP)

	# 2. Confirmar soltando [R]
	var res: Vector2i = menu.close_menu()
	assert(menu.is_menu_open() == false, "Menú debe reportar cerrado")
	assert(res.x == PartEnums.PartDirection.UP, "Soltar en sector Arriba debe rotar a UP")

	print("   ✅ Interacción radial de apuntado y confirmación validada")

func _test_vehicle_checks_dialog_and_refresh() -> void:
	print("\n[4] Verificando diálogo de Chequeos del Vehículo & Transmisión [X] sin errores...")
	var bm: BuildMode = BuildModeScript.new()
	var vg: Node = VehicleGraphScript.new()
	bm.VehicleGraph = vg
	bm._ready()

	# Añadir motor, ejes y ruedas para probar telemetría completa
	var motor_cfg := PartConfig.make(23, Vector3i(0, 0, 0), PartEnums.PartDirection.NORTH, 0, 3)
	var axle_cfg := PartConfig.make(15, Vector3i(0, 0, 3), PartEnums.PartDirection.EAST, 0, 7)
	var wheel_cfg := PartConfig.make(26, Vector3i(3, 0, 3), PartEnums.PartDirection.NORTH, 0, 3)
	vg.add_part(motor_cfg)
	vg.add_part(axle_cfg)
	vg.add_part(wheel_cfg)

	var checks: CanvasLayer = VehicleChecksScript.new()
	checks.set_build_mode(bm)
	checks._ready()

	assert(checks.layer == 20, "VehicleChecksDialog debe estar en CanvasLayer 20")
	assert(checks.visible == false, "Debe iniciar oculto")

	# Abrir y refrescar: no debe lanzar ninguna excepción ni error de formato
	checks.open()
	assert(checks.visible == true, "Debe estar visible tras open()")
	assert(checks._motors_label.text.contains("Motores detectados: 1"), "Debe reportar 1 motor")
	assert(checks._wheels_label.text.contains("Ruedas motrices acopladas"), "Debe reportar ruedas acopladas")

	var closed_emitted := [false]
	checks.dialog_closed.connect(func(): closed_emitted[0] = true)

	checks.close()
	assert(checks.visible == false, "Debe quedar invisible tras close()")
	assert(closed_emitted[0] == true, "Señal dialog_closed debe emitirse")

	print("   ✅ Diálogo de chequeos técnicos [X] refrescado con telemetría exacta")

func _test_shortcuts_dialog() -> void:
	print("\n[5] Verificando diálogo de Atajos y Guía de Teclado [F1]...")
	var dlg: CanvasLayer = ShortcutsDialogScript.new()
	dlg._ready()

	assert(dlg.layer == 25, "ShortcutsDialog debe estar en CanvasLayer 25")
	assert(dlg.visible == false, "Debe iniciar oculto")

	var opened: bool = dlg.toggle_dialog()
	assert(opened == true, "toggle_dialog() debe abrir el panel")
	assert(dlg.visible == true, "Debe ser visible")

	var closed_emitted := [false]
	dlg.dialog_closed.connect(func(): closed_emitted[0] = true)

	var closed: bool = dlg.toggle_dialog()
	assert(closed == false, "Segundo toggle_dialog() debe cerrar el panel")
	assert(dlg.visible == false, "Debe quedar invisible")
	assert(closed_emitted[0] == true, "Señal dialog_closed debe emitirse")

	print("   ✅ Diálogo de atajos [F1] opera correctamente")

func _test_hud_build_cleaned_layout_and_signals() -> void:
	print("\n[6] Verificando layout limpio de HudBuild y señales...")
	var hud: HudBuild = HudBuildScript.new()
	hud._ready()

	var checks_signal_fired := [false]
	var shortcuts_signal_fired := [false]
	hud.vehicle_checks_requested.connect(func(): checks_signal_fired[0] = true)
	hud.shortcuts_requested.connect(func(): shortcuts_signal_fired[0] = true)

	hud.vehicle_checks_requested.emit()
	assert(checks_signal_fired[0] == true, "vehicle_checks_requested debe emitirse")

	hud.shortcuts_requested.emit()
	assert(shortcuts_signal_fired[0] == true, "shortcuts_requested debe emitirse")

	hud.update_rotation(PartEnums.PartDirection.NORTH)
	assert(hud._rot_label.text.begins_with("NORTH"), "Etiqueta de dirección debe reflejar NORTH")

	print("   ✅ HudBuild limpio con botones [X] Chequeos y [F1] Atajos validado")

func _test_build_mode_radial_integration_and_shortcuts() -> void:
	print("\n[7] Verificando integración en BuildMode de [R], [X] y [F1]...")
	var bm: BuildMode = BuildModeScript.new()
	var vg: Node = VehicleGraphScript.new()
	bm.VehicleGraph = vg
	bm._ready()

	var checks_fired := [false]
	var shortcuts_fired := [false]
	bm.checks_dialog_requested.connect(func(): checks_fired[0] = true)
	bm.shortcuts_dialog_requested.connect(func(): shortcuts_fired[0] = true)

	# Simular pulsación de tecla X
	var ev_x := InputEventKey.new()
	ev_x.pressed = true
	ev_x.keycode = KEY_X
	bm._unhandled_input(ev_x)
	assert(checks_fired[0] == true, "Tecla [X] debe emitir checks_dialog_requested")

	# Simular pulsación de tecla F1
	var ev_f1 := InputEventKey.new()
	ev_f1.pressed = true
	ev_f1.keycode = KEY_F1
	bm._unhandled_input(ev_f1)
	assert(shortcuts_fired[0] == true, "Tecla [F1] debe emitir shortcuts_dialog_requested")

	# Menú radial presente en BuildMode
	assert(bm._radial_menu != null, "_radial_menu debe instanciarse en BuildMode._ready()")

	# Simular tap rápido en R (< 220ms) -> cicla el Roll 90°
	bm.selected_rotation = 0
	bm._enter_rotation_mode()
	assert(bm._r_held == true, "_r_held debe ser true durante enter_rotation_mode")
	bm._exit_rotation_mode()
	assert(bm._r_held == false, "_r_held debe ser false tras exit_rotation_mode")
	assert(bm.selected_rotation == 1, "Tap rápido en R debe ciclar el Roll a 1 (90°)")

	print("   ✅ BuildMode orquesta el menú radial [R], [X] Chequeos y [F1] Atajos perfectamente")
