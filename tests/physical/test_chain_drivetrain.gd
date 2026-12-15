## test_chain_drivetrain.gd
## Gate 2.1 — Validación física empírica para Transmisión por Cadena (PART_GEAR_CHAIN = 305):
##   1. Sin cadena: motor delantero no transmite par al eje trasero distante (0 ruedas motrices atrás).
##   2. Con cadena (ChainTool / VehicleGraph.add_chain_link): transmite par al eje trasero distante
##      en el mismo sentido (+), genera ChainVisual animado y mueve el vehículo hasta sensor Area3D.
##   3. Persistencia .rsd: guardar y recargar conserva chain_links.

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartConfig = preload("res://core/part_config.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const BlueprintManager = preload("res://core/blueprint_manager.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Gate 2.1: Transmisión por Cadena entre Ejes Distantes (PART_GEAR_CHAIN) ===")
	_test_chain_persistence_and_disconnection()
	await _test_physical_chain_drive()
	quit(0)

func _test_chain_persistence_and_disconnection() -> void:
	print("[1] Verificando desconexión sin cadena vs conexión con cadena y persistencia .rsd...")
	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 0, 0)))
	assert(graph.add_part(PartConfig.make(260, Vector3i(-3, 6, -6), 1, 0))) # V-Engine adelante izquierda
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, 6), 1, 0, 7)))  # Eje trasero estándar len=7
	assert(graph.add_part(PartConfig.make(305, Vector3i(0, 6, -6), 1, 0)))   # Piñón delantero en X=0
	assert(graph.add_part(PartConfig.make(305, Vector3i(0, 3, 6), 1, 0)))    # Piñón trasero en X=0 (sobre eje trasero)
	assert(graph.add_part(PartConfig.make(135, Vector3i(-3, 3, 6), 1, 0)))
	assert(graph.add_part(PartConfig.make(135, Vector3i(3, 3, 6), 1, 0)))

	var typed: Array[PartConfig] = []
	var wheels: Array[PartConfig] = []
	for c in graph.get_all_configs():
		typed.append(c)
		if c.part_type == 135:
			wheels.append(c)

	# Sin cadena -> 0 ruedas traseras motrices
	var res_no_chain := PowertrainSolver.solve(typed, wheels, [])
	assert(res_no_chain.powered_wheel_indices.is_empty(), "Sin cadena el eje trasero distante NO debe tener tracción")

	# Con cadena entre (0,6,-6) y (0,3,6)
	assert(graph.add_chain_link(Vector3i(0, 6, -6), Vector3i(0, 3, 6)), "Debe enlazar ambos piñones coplanares")
	var res_chain := PowertrainSolver.solve(typed, wheels, graph.chain_links)
	assert(res_chain.powered_wheel_indices.size() == 2, "Con cadena las 2 ruedas traseras deben recibir tracción")
	assert(res_chain.chain_links.size() == 1, "Debe resolver 1 enlace de cadena")

	# Guardar y recargar .rsd
	assert(BlueprintManager.save_blueprint("Test_Chain_V2", graph))
	var graph2 := VehicleGraph.new()
	assert(BlueprintManager.load_blueprint("Test_Chain_V2", graph2))
	assert(graph2.chain_links.size() == 1, "El archivo .rsd debe preservar chain_links al recargar")
	print("   ✅ Desconexión sin cadena, tracción con cadena y persistencia .rsd verificadas")

func _test_physical_chain_drive() -> void:
	print("[2] Ejecutando prueba física empírica con transmisión por cadena hasta sensor Area3D...")
	var world := Node3D.new()
	world.name = "ChainTestWorld"
	root.add_child(world)

	var ground := StaticBody3D.new()
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(24.0, 1.0, 40.0)
	gcol.shape = gbox
	ground.add_child(gcol)
	ground.position = Vector3(0.0, -0.5, -10.0)
	world.add_child(ground)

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

	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 0, 0)))
	# Soporte lateral (-3, 3, -3) para conectar motor en 1 sola isla conexa
	assert(graph.add_part(PartConfig.make(9, Vector3i(-3, 3, -3), 0, 0)))
	# Motor V-Engine adelante (-3, 6, -3) + eje (0, 6, -3) + piñón en X=0
	assert(graph.add_part(PartConfig.make(260, Vector3i(-3, 6, -3), 1, 0)))
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 6, -3), 1, 0, 7)))
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7)))
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, 6), 1, 0, 7)))
	assert(graph.add_part(PartConfig.make(305, Vector3i(0, 6, -3), 1, 0)))
	# Piñón trasero en (0, 3, 6) sobre eje trasero (0, 3, 6) -> coplanar X=0
	assert(graph.add_part(PartConfig.make(305, Vector3i(0, 3, 6), 1, 0)))
	for wx in [-3, 3]:
		assert(graph.add_part(PartConfig.make(135, Vector3i(wx, 3, -6), 1, 0)))
		assert(graph.add_part(PartConfig.make(135, Vector3i(wx, 3, 6), 1, 0)))
	assert(graph.add_chain_link(Vector3i(0, 6, -3), Vector3i(0, 3, 6)))
	assert(graph.get_connected_components().size() == 1, "Debe ser 1 sola isla conexa")

	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	var ok: bool = spawner.spawn_from_graph(graph, Vector3(0.0, 0.55, 2.0))
	assert(ok, "VehicleSpawner falló con cadena")
	assert(spawner.drive_controller.chain_visuals.size() == 1, "Debe generar 1 ChainVisual animado")

	spawner.drive_controller.control_override_active = true
	spawner.drive_controller.override_throttle = 1.0

	var chain_vis: Node3D = spawner.drive_controller.chain_visuals[0]
	var reached_goal := false
	for _t in range(360):
		var yaw: float = spawner.chassis.global_transform.basis.get_euler().y
		spawner.drive_controller.override_steer = clampf(-yaw * 0.8 - spawner.chassis.global_position.x * 0.05, -0.25, 0.25)
		await physics_frame
		if goal_area.overlaps_body(spawner.chassis):
			reached_goal = true
			break

	var chain_phase: float = float(chain_vis.get_meta("chain_loop")["phase"])
	assert(chain_phase > 0.01, "Los eslabones de la cadena deben animarse durante la marcha")
	if reached_goal:
		print("================================================================================")
		print("[TEST-FISICO:EXITO] Transmisión por Cadena (PART_GEAR_CHAIN = 305)")
		print("- Evento: Motor delantero transmitió par por cadena al eje trasero distante hasta sensor Area3D")
		print("- Qué pasó: Posición Z=%.2fm, RPM=%.0f, Par=%.1f Nm, Fase Eslabones=%.2fm" % [
			spawner.chassis.global_position.z, spawner.drive_controller.current_rpm,
			spawner.drive_controller.current_torque, chain_phase
		])
		print("- Por qué pasó: ChainLinkSolver enlazó los piñones coplanares en el mismo sentido de giro y MultiMesh animó los eslabones")
		print("================================================================================")
	else:
		print("[TEST-FISICO:FALLO] No cruzó el sensor Area3D (Z=%.2fm)" % spawner.chassis.global_position.z)
		world.queue_free()
		quit(1)
		return

	world.queue_free()
