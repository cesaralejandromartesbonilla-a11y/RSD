## test_fuel_consumption_system.gd
## Test empírico del sistema opcional de consumo de combustible:
## 1) Checkbox en ModeSwitchMenu ("⛽ Consumo de combustible").
## 2) Selector de fluido en PartConfigPanel (agua <-> combustible) y cableado FLUID_FUEL.
## 3) Consumo real en DriveController: sin consumo opcional corre libre, con consumo activo
##    sin tanque se detiene (stalled), y con tanque conectado avanza y consume litros reales.

extends SceneTree

const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")
const ModeSwitchMenuScript = preload("res://ui/mode_switch_menu.gd")
const PartConfigPanelScript = preload("res://ui/part_config_panel.gd")
const HoseToolScript = preload("res://building/hose_tool.gd")
const PartPortSpec = preload("res://core/part_port_spec.gd")

func _init() -> void:
	call_deferred("_run_all")

func _run_all() -> void:
	print("=== RSD Test Empírico: Consumo Opcional de Combustible + Tanque 375 ===")
	await _test_ui_and_hose_wiring()
	await _test_fuel_consumption_physics()
	quit(0)

func _mk_part(pt: int, pos: Vector3i, dir: int = 0, rot: int = 0, vlen: int = 3) -> PartConfig:
	var c := PartConfig.new()
	c.part_type = pt
	c.position = pos
	c.direction = dir
	c.rotation = rot
	c.length_in_voxels = vlen
	return c

func _test_ui_and_hose_wiring() -> void:
	var menu := ModeSwitchMenuScript.new()
	root.add_child(menu)
	await process_frame
	assert(not menu.is_fuel_consumption_enabled(), "El consumo de combustible debe iniciar desactivado")
	menu.set_fuel_consumption_enabled(true)
	assert(menu.is_fuel_consumption_enabled(), "set_fuel_consumption_enabled(true) debe activar la casilla")
	menu.queue_free()

	var graph := VehicleGraphScript.new()
	var tank_cfg := _mk_part(375, Vector3i(0, 3, 0))
	var eng_cfg := _mk_part(372, Vector3i(0, 0, 0)) # Culata / Tapadera del motor modular
	graph.add_part(tank_cfg)
	graph.add_part(eng_cfg)

	var panel := PartConfigPanelScript.new()
	root.add_child(panel)
	panel.open_for_part(graph, tank_cfg)
	await process_frame
	assert(panel.visible, "PartConfigPanel debe abrirse para el Tanque 375")
	graph.set_part_setting(tank_cfg.position, "fluid_type", "fuel")
	panel.queue_free()

	var htool := HoseToolScript.new()
	# Orden: primero tapadera del motor (372), luego tanque con combustible (375)
	var r1 := htool.handle_part_click(graph, eng_cfg)
	assert(bool(r1.get("ok", false)), "Debe seleccionar puerto de combustible en tapadera 372")
	var r2 := htool.handle_part_click(graph, tank_cfg)
	assert(bool(r2.get("ok", false)), "Debe conectar manguera FLUID_FUEL desde tapadera 372 hacia tanque 375")
	assert(graph.hose_links.size() == 1 and int(graph.hose_links[0].get("port_type", -1)) == PartPortSpec.PortType.FLUID_FUEL)
	print("   ✅ UI ModeSwitchMenu, PartConfigPanel y HoseTool FLUID_FUEL (tapadera 372 -> tanque 375) verificados")

func _build_combustion_car(with_tank: bool, fuel_enabled: bool) -> Node:
	var graph := VehicleGraphScript.new()
	graph.fuel_consumption_enabled = fuel_enabled
	graph.add_part(_mk_part(9, Vector3i(0, 3, -3), 1, 0))
	graph.add_part(_mk_part(9, Vector3i(0, 3, 0), 0, 0))
	graph.add_part(_mk_part(260, Vector3i(0, 3, 3), 1, 0)) # V-Engine combustión en eje X
	graph.add_part(_mk_part(15, Vector3i(0, 3, -3), 1, 0, 7))
	graph.add_part(_mk_part(15, Vector3i(0, 3, 3), 1, 0, 7))
	for wx in [-3, 3]:
		graph.add_part(_mk_part(135, Vector3i(wx, 3, -3), 1, 0))
		graph.add_part(_mk_part(135, Vector3i(wx, 3, 3), 1, 0))
	if with_tank:
		var tank := _mk_part(375, Vector3i(0, 6, 3))
		graph.add_part(tank)
		graph.set_part_setting(tank.position, "fluid_type", "fuel")
		graph.add_hose_link(tank.position, "fuel_out", Vector3i(0, 3, 3), "fuel_in", PartPortSpec.PortType.FLUID_FUEL)
	return graph

func _create_world() -> Node3D:
	var world := Node3D.new()
	root.add_child(world)
	var floor_b := StaticBody3D.new()
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(120.0, 1.0, 120.0)
	fcol.shape = fbox
	floor_b.position = Vector3(0.0, -0.5, 0.0)
	floor_b.add_child(fcol)
	world.add_child(floor_b)
	return world

func _test_fuel_consumption_physics() -> void:
	var world := _create_world()

	# Caso 1: consumo activado SIN tanque -> motor parado (stalled)
	var g_nofuel := _build_combustion_car(false, true)
	var sp1 := VehicleSpawnerScript.new()
	world.add_child(sp1)
	assert(sp1.spawn_from_graph(g_nofuel, Vector3(0.0, 0.55, 0.0)))
	for _i in range(5):
		await physics_frame
	sp1.drive_controller.control_override_active = true
	sp1.drive_controller.override_throttle = 1.0
	for _t in range(20):
		await physics_frame
	assert(sp1.drive_controller.engine_stalled, "Sin combustible y con consumo activo el motor debe detenerse")
	sp1.queue_free()

	# Caso 2: consumo activado CON tanque conectado -> avanza y consume litros
	var g_fuel := _build_combustion_car(true, true)
	var sp2 := VehicleSpawnerScript.new()
	world.add_child(sp2)
	assert(sp2.spawn_from_graph(g_fuel, Vector3(0.0, 0.55, 0.0)))
	for _i in range(10):
		await physics_frame
	var start_z: float = sp2.chassis.global_position.z
	var start_l: float = sp2.drive_controller.get_total_fuel_liters()
	assert(absf(start_l - 100.0) < 0.1, "Tanque inicial debe tener 100.0 L (obtenido %.2f)" % start_l)
	sp2.drive_controller.control_override_active = true
	sp2.drive_controller.override_throttle = 1.0
	for _t in range(90):
		await physics_frame
	var end_l: float = sp2.drive_controller.get_total_fuel_liters()
	var delta_z: float = start_z - sp2.chassis.global_position.z
	assert(not sp2.drive_controller.engine_stalled, "Con tanque conectado no debe detenerse")
	assert(delta_z > 0.5, "Con combustible conectado debe avanzar (ΔZ=%.2fm)" % delta_z)
	assert(end_l < start_l - 0.5, "Debe consumir combustible real (%.2f L -> %.2f L)" % [start_l, end_l])

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Sistema Opcional de Consumo de Combustible (Tanque 375)")
	print("- Evento: Vehículo de combustión probado con 'Consumo de combustible' activado")
	print("- Qué pasó: Sin tanque quedó detenido (stalled); con tanque 375 avanzó ΔZ=%.2fm y consumió %.2f L" % [delta_z, start_l - end_l])
	print("- Por qué pasó: FluidTankSolver + HoseNetworkSolver enlazaron el tanque y DriveController quemó combustible")
	print("================================================================================")
	world.queue_free()
