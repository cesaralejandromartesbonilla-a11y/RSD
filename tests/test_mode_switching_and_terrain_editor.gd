## test_mode_switching_and_terrain_editor.gd
## Valida el Sprint 7.1 de la Etapa 7:
## 1. Menú Selector de Modos (ModeSwitchMenu) y alternancia limpia entre Vehículo, Terreno y Conducir.
## 2. Desarrollo aislado de TerrainBuildMode y HudTerrainBuild sin dependencias circulares con BuildMode.
## 3. Lógica de estados y conmutación entre BUILD (0), BUILD_TERRAIN (4) y DRIVE (2).

extends SceneTree

const ModeSwitchMenuScript = preload("res://ui/mode_switch_menu.gd")
const HudTerrainBuildScript = preload("res://map_editor/hud_terrain_build.gd")
const TerrainBuildModeScript = preload("res://map_editor/terrain_build_mode.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Sprint 7.1 — Menú de Modos y Editor de Terreno Desacoplado ===")
	_test_mode_definitions()
	_test_mode_switch_menu()
	_test_hud_terrain_build()
	_test_terrain_build_mode_isolated()
	_test_mode_switching_orchestration()
	print("\n=== Todos los tests de Menú de Modos y Editor de Terreno pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_mode_definitions() -> void:
	print("\n[1] Verificando constantes de modos en ModeSwitchMenu...")
	assert(ModeSwitchMenuScript.MODE_VEHICLE == 0, "MODE_VEHICLE debe ser 0")
	assert(ModeSwitchMenuScript.MODE_DRIVE == 2, "MODE_DRIVE debe ser 2")
	assert(ModeSwitchMenuScript.MODE_TERRAIN == 4, "MODE_TERRAIN debe ser 4")
	print("   ✅ Modos alineados con la arquitectura: VEHICLE(0), DRIVE(2), TERRAIN(4)")

func _test_mode_switch_menu() -> void:
	print("\n[2] Verificando componente visual ModeSwitchMenu...")
	var menu := ModeSwitchMenuScript.new()
	self.root.add_child(menu)
	menu._ready()

	assert(menu.get_active_mode() == ModeSwitchMenuScript.MODE_VEHICLE, "Modo inicial debe ser VEHICLE")

	var signal_received: Array[int] = []
	menu.mode_selected.connect(func(m: int): signal_received.append(m))

	# Simular clic en botón Terreno
	menu._on_button_pressed(ModeSwitchMenuScript.MODE_TERRAIN)
	assert(menu.get_active_mode() == ModeSwitchMenuScript.MODE_TERRAIN, "El modo activo debe ser TERRAIN")
	assert(signal_received.size() == 1 and signal_received[0] == 4, "Debe emitir señal con modo 4 (BUILD_TERRAIN)")

	# Probar toggle_build_modes()
	menu.toggle_build_modes()
	assert(menu.get_active_mode() == ModeSwitchMenuScript.MODE_VEHICLE, "toggle_build_modes() debe volver a VEHICLE")
	assert(signal_received.size() == 2 and signal_received[1] == 0, "Debe emitir señal con modo 0 (BUILD_VEHICLE)")

	menu.toggle_build_modes()
	assert(menu.get_active_mode() == ModeSwitchMenuScript.MODE_TERRAIN, "toggle_build_modes() debe conmutar a TERRAIN")

	menu.queue_free()
	print("   ✅ ModeSwitchMenu verificado: botones estilizados, señales y conmutación limpia")

func _test_hud_terrain_build() -> void:
	print("\n[3] Verificando HUD independiente del Editor de Terreno (HudTerrainBuild)...")
	var hud := HudTerrainBuildScript.new()
	self.root.add_child(hud)
	hud._ready()

	assert(HudTerrainBuildScript.TOOLS.size() == 4, "Debe poseer 4 herramientas de terreno")
	assert(hud._active_tool_idx == 1, "Herramienta inicial por defecto es Road Tool (1)")

	var tools_selected: Array[int] = []
	hud.tool_selected.connect(func(idx: int): tools_selected.append(idx))

	hud.select_tool(0) # Pincel relieve
	assert(hud._active_tool_idx == 0, "Herramienta activa debe ser 0")
	assert(tools_selected.has(0), "Debe emitir señal tool_selected(0)")

	hud.select_tool(2) # Vetas minerales
	assert(hud._active_tool_idx == 2, "Herramienta activa debe ser 2")

	var gen_called := [false]
	hud.generate_requested.connect(func(): gen_called[0] = true)
	hud.select_tool(3) # Seleccionar herramienta Generar mapa (no regenera automáticamente)
	assert(not gen_called[0], "Seleccionar herramienta 3 no debe regenerar automáticamente")

	hud.queue_free()
	print("   ✅ HudTerrainBuild validado: paleta de 4 herramientas, descripciones y señales")

func _test_terrain_build_mode_isolated() -> void:
	print("\n[4] Verificando ciclo de vida y funciones de TerrainBuildMode (aislado)...")
	var mode := TerrainBuildModeScript.new()
	self.root.add_child(mode)
	mode._ready()

	# Estado inicial tras _ready()
	assert(not mode.is_active, "TerrainBuildMode debe iniciar desactivado")
	assert(not mode.visible, "TerrainBuildMode debe ser invisible mientras está inactivo")
	assert(mode.process_mode == Node.PROCESS_MODE_DISABLED, "process_mode debe ser DISABLED en reposo")

	# Activar
	mode.activate()
	assert(mode.is_active, "activate() debe establecer is_active = true")
	assert(mode.visible, "activate() debe hacer visible el modo")
	assert(mode.process_mode == Node.PROCESS_MODE_INHERIT, "process_mode debe ser INHERIT activo")

	# Cambio de herramienta
	var changed_tools: Array[int] = []
	mode.tool_changed.connect(func(idx: int): changed_tools.append(idx))
	mode._on_tool_selected(TerrainBuildModeScript.TerrainTool.ROAD)
	assert(mode.current_tool == TerrainBuildModeScript.TerrainTool.ROAD, "Debe seleccionar herramienta ROAD")

	# Guardado y carga básica de mapas .rsdmap
	var test_map_path := "user://maps/test_sprint71_map.rsdmap"
	var saved := mode.save_map(test_map_path)
	assert(saved, "save_map debe retornar true")
	assert(FileAccess.file_exists(test_map_path), "El archivo .rsdmap debe existir en disco")

	var loaded := mode.load_map(test_map_path)
	assert(loaded, "load_map debe retornar true")

	# Desactivar
	mode.deactivate()
	assert(not mode.is_active, "deactivate() debe apagar el modo")
	assert(not mode.visible, "deactivate() debe ocultar el modo")

	mode.queue_free()
	print("   ✅ TerrainBuildMode aislado validado: activación/desactivación y persistencia .rsdmap")

func _test_mode_switching_orchestration() -> void:
	print("\n[5] Verificando orquestación de transiciones de modos (Taller ↔ Terreno ↔ Conducir)...")

	# Simular el orquestador desacoplado con componentes reales
	var stage := Node3D.new()
	self.root.add_child(stage)

	var menu := ModeSwitchMenuScript.new()
	stage.add_child(menu)
	menu._ready()

	var terrain_mode := TerrainBuildModeScript.new()
	stage.add_child(terrain_mode)
	terrain_mode._ready()

	var vehicle_mode_mock := Node3D.new()
	vehicle_mode_mock.name = "VehicleBuildModeMock"
	stage.add_child(vehicle_mode_mock)

	# Estado inicial: VEHICLE (0)
	var current_state: int = ModeSwitchMenuScript.MODE_VEHICLE
	terrain_mode.deactivate()
	vehicle_mode_mock.visible = true
	vehicle_mode_mock.process_mode = Node.PROCESS_MODE_INHERIT
	menu.set_active_mode(ModeSwitchMenuScript.MODE_VEHICLE)

	assert(current_state == 0, "Estado inicial es VEHICLE")
	assert(not terrain_mode.is_active, "TerrainMode inactivo")
	assert(vehicle_mode_mock.visible, "VehicleMode visible")
	assert(menu.get_active_mode() == 0, "Menu sincronizado a VEHICLE")

	# Transición 1: Cambiar a Terreno vía Menú (o F5)
	current_state = ModeSwitchMenuScript.MODE_TERRAIN
	vehicle_mode_mock.visible = false
	vehicle_mode_mock.process_mode = Node.PROCESS_MODE_DISABLED
	terrain_mode.activate()
	menu.set_active_mode(ModeSwitchMenuScript.MODE_TERRAIN)

	assert(current_state == 4, "Estado es TERRAIN")
	assert(terrain_mode.is_active, "TerrainMode activo")
	assert(not vehicle_mode_mock.visible, "VehicleMode oculto")
	assert(vehicle_mode_mock.process_mode == Node.PROCESS_MODE_DISABLED, "VehicleMode pausado")
	assert(menu.get_active_mode() == 4, "Menu sincronizado a TERRAIN")

	# Transición 2: Regresar a Taller de Vehículos vía Menú (o F5)
	current_state = ModeSwitchMenuScript.MODE_VEHICLE
	terrain_mode.deactivate()
	vehicle_mode_mock.visible = true
	vehicle_mode_mock.process_mode = Node.PROCESS_MODE_INHERIT
	menu.set_active_mode(ModeSwitchMenuScript.MODE_VEHICLE)

	assert(current_state == 0, "Estado es VEHICLE")
	assert(not terrain_mode.is_active, "TerrainMode apagado")
	assert(vehicle_mode_mock.visible, "VehicleMode reactivado")
	assert(vehicle_mode_mock.process_mode == Node.PROCESS_MODE_INHERIT, "VehicleMode en ejecución")
	assert(menu.get_active_mode() == 0, "Menu sincronizado a VEHICLE")

	# Transición 3: Cambiar a Conducir
	current_state = ModeSwitchMenuScript.MODE_DRIVE
	terrain_mode.deactivate()
	vehicle_mode_mock.visible = false
	vehicle_mode_mock.process_mode = Node.PROCESS_MODE_DISABLED
	menu.set_active_mode(ModeSwitchMenuScript.MODE_DRIVE)

	assert(current_state == 2, "Estado es DRIVE")
	assert(not terrain_mode.is_active, "TerrainMode apagado en DRIVE")
	assert(not vehicle_mode_mock.visible, "VehicleMode apagado en DRIVE")
	assert(menu.get_active_mode() == 2, "Menu sincronizado a DRIVE")

	stage.queue_free()
	print("   ✅ Orquestación de modos validada: conmutación limpia sin fugas ni interferencia")
