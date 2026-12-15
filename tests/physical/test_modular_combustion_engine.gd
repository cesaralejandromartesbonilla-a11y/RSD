## test_modular_combustion_engine.gd
## Gate M2 — Validación física empírica para Motores de Combustión Modulares por Partes:
##   1. Cilindro sin culata (370 + 371) -> 0 Nm y sin encendido.
##   2. Ensamblaje L4 en línea (4x370 + 4x371 + 4x372) -> INLINE, 4 cil, 220 Nm, fases 4T.
##   3. Vehículo físico real impulsado por motor modular L2 (2x370 + 2x371 + 2x372)
##      con eje pasante, sensor Area3D objetivo y verificación empírica de oscilación de pistones.

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartConfig = preload("res://core/part_config.gd")
const ModularEngineSolver = preload("res://core/modular_engine_solver.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Gate M2: Motores Modulares por Partes (Lógica + Física + Pistones) ===")
	_test_incomplete_without_head()
	_test_inline_l4_assembly()
	await _test_physical_modular_drive()
	quit(0)

func _test_incomplete_without_head() -> void:
	print("[1] Verificando que cilindro sin culata (370 + 371) NO genera par...")
	var configs: Array[PartConfig] = [
		PartConfig.make(370, Vector3i(0, 3, 0), 1, 0),
		PartConfig.make(371, Vector3i(0, 6, 0), 0, 0),
	]
	var asms := ModularEngineSolver.solve_assemblies(configs)
	assert(asms.size() == 1, "Debe detectar 1 ensamblaje incompleto")
	assert(asms[0].cylinders.is_empty(), "Sin culata no debe haber cilindros completos")
	assert(asms[0].incomplete_cylinders == 1, "Debe reportar 1 cilindro incompleto")
	assert(is_zero_approx(asms[0].torque_output), "Par sin culata debe ser 0.0 Nm")

	var wheels: Array[PartConfig] = []
	var pt_res := PowertrainSolver.solve(configs, wheels)
	assert(not pt_res.has_engine, "PowertrainSolver no debe activar motor sin culata")
	print("   ✅ Cilindro sin culata bloqueado correctamente (0.0 Nm, '%s')" % pt_res.powertrain_summary)

func _test_inline_l4_assembly() -> void:
	print("[2] Verificando ensamblaje L4 en línea (4x370 + 4x371 + 4x372)...")
	var configs: Array[PartConfig] = []
	for i in range(4):
		var x: int = i * 3
		configs.append(PartConfig.make(370, Vector3i(x, 3, 0), 1, 0))
		configs.append(PartConfig.make(371, Vector3i(x, 6, 0), 0, 0))
		configs.append(PartConfig.make(372, Vector3i(x, 9, 0), 0, 0))
	var asms := ModularEngineSolver.solve_assemblies(configs)
	assert(asms.size() == 1, "Los 4 cárteres coaxiales deben unirse en 1 motor L4")
	assert(asms[0].layout == ModularEngineSolver.EngineLayout.INLINE, "Disposición debe ser INLINE")
	assert(asms[0].cylinders.size() == 4, "Debe tener 4 cilindros completos")
	assert(is_equal_approx(asms[0].torque_output, 220.0), "Par L4 esperado = 220 Nm")
	assert(asms[0].firing_phases.size() == 4, "Debe calcular 4 fases de encendido")
	print("   ✅ L4 verificado: %s | Fases: %s" % [asms[0].summary, str(asms[0].firing_phases)])

func _test_physical_modular_drive() -> void:
	print("[3] Ejecutando prueba física empírica con motor modular L2 y sensor Area3D...")
	var world := Node3D.new()
	world.name = "ModularEngineTestWorld"
	root.add_child(world)

	# Pista plana sólida
	var ground := StaticBody3D.new()
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(24.0, 1.0, 40.0)
	gcol.shape = gbox
	ground.add_child(gcol)
	ground.position = Vector3(0.0, -0.5, -10.0)
	world.add_child(ground)

	# Sensor Area3D objetivo a 8m adelante (-Z)
	var goal_area := Area3D.new()
	goal_area.name = "GoalSensor"
	goal_area.collision_mask = 0xFFFFFFFF
	goal_area.monitoring = true
	var acol := CollisionShape3D.new()
	var abox := BoxShape3D.new()
	abox.size = Vector3(20.0, 5.0, 4.0)
	acol.shape = abox
	goal_area.add_child(acol)
	goal_area.position = Vector3(0.0, 1.5, -8.0)
	world.add_child(goal_area)

	# Vehículo 4x4 con motor modular L2: 2 cárteres (370) en (0,3,6) y (3,3,6) -> eje trasero atravesándolos
	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 0, 0)))
	# Motor L2: 2 cárteres (370), 2 cilindros (371), 2 culatas (372)
	assert(graph.add_part(PartConfig.make(370, Vector3i(0, 3, 6), 1, 0)))
	assert(graph.add_part(PartConfig.make(371, Vector3i(0, 6, 6), 0, 0)))
	assert(graph.add_part(PartConfig.make(372, Vector3i(0, 9, 6), 0, 0)))
	assert(graph.add_part(PartConfig.make(370, Vector3i(3, 3, 6), 1, 0)))
	assert(graph.add_part(PartConfig.make(371, Vector3i(3, 6, 6), 0, 0)))
	assert(graph.add_part(PartConfig.make(372, Vector3i(3, 9, 6), 0, 0)))
	# Ejes y ruedas Off-Road L
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7)))
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, 6), 1, 0, 10)))
	for wx in [-3, 3]:
		assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_WHEEL_DIRT_3, Vector3i(wx, 3, -6), 1, 0)))
	assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_WHEEL_DIRT_3, Vector3i(-3, 3, 6), 1, 0)))
	assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_WHEEL_DIRT_3, Vector3i(6, 3, 6), 1, 0)))

	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	var ok: bool = spawner.spawn_from_graph(graph, Vector3(0.0, 0.55, 2.0))
	assert(ok, "VehicleSpawner falló con motor modular L2")
	assert(spawner.drive_controller.piston_animators.size() == 2,
		"Deben vincularse 2 pistones animados (obtenido %d)" % spawner.drive_controller.piston_animators.size())

	spawner.drive_controller.control_override_active = true
	spawner.drive_controller.override_throttle = 1.0

	var p0_node: Node3D = spawner.drive_controller.piston_animators[0]["node"]
	var min_py: float = 999.0
	var max_py: float = -999.0
	var reached_goal := false

	for _t in range(360):
		var yaw: float = spawner.chassis.global_transform.basis.get_euler().y
		spawner.drive_controller.override_steer = clampf(-yaw * 0.8 - spawner.chassis.global_position.x * 0.05, -0.25, 0.25)
		await physics_frame
		min_py = minf(min_py, p0_node.position.y)
		max_py = maxf(max_py, p0_node.position.y)
		if goal_area.overlaps_body(spawner.chassis):
			reached_goal = true
			break

	var piston_travel: float = max_py - min_py
	assert(piston_travel > 0.05, "El pistón debe oscilar físicamente (recorrido=%.4f)" % piston_travel)
	if reached_goal:
		print("================================================================================")
		print("[TEST-FISICO:EXITO] Motor Modular L2 (370+371+372) en Marcha Real")
		print("- Evento: Vehículo impulsado por motor L2 modular cruzó sensor Area3D en Z=-8m")
		print("- Qué pasó: Posición Z=%.2fm, RPM=%.0f, Par=%.1f Nm, Carrera Pistón=%.3fm" % [
			spawner.chassis.global_position.z, spawner.drive_controller.current_rpm,
			spawner.drive_controller.current_torque, piston_travel
		])
		print("- Por qué pasó: ModularEngineSolver ensambló 2 cilindros completos sobre 2 cárteres coaxiales y DriveController animó los pistones")
		print("================================================================================")
	else:
		print("[TEST-FISICO:FALLO] No cruzó el sensor Area3D (Z=%.2fm)" % spawner.chassis.global_position.z)
		world.queue_free()
		quit(1)
		return

	world.queue_free()
