## test_piston_telescopic_and_databridge.gd
## Validación empírica:
##   1. Pistón Telescópico Multietapa: PistonStage_0, PistonStage_1 y PistonRod se escalonan
##      sin huecos visuales al extenderse hasta 1.0m.
##   2. Bloque Conector de Datos (PART_DATA_BRIDGE = 376): enlaza Isla A (con motor) e Isla B
##      (eje con ruedas separado) mediante manguera DATA_BUS, creando DataBridgeHose y
##      retransmitiendo tracción/freno a las ruedas de la Isla B.

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const PartPortSpec = preload("res://core/part_port_spec.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const SuspensionMeshBuilder = preload("res://core/meshes/suspension_mesh_builder.gd")
const DataBridgeSolver = preload("res://core/data_bridge_solver.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Test Empírico: Pistón Telescópico Multietapa y Conector de Datos (376) ===")
	_test_telescopic_stages()
	await _test_inter_island_data_bridge()
	quit(0)

func _test_telescopic_stages() -> void:
	var pvis := PartMeshFactory.create_visual_node(PartConfig.make(140, Vector3i.ZERO), 0.5)
	assert(pvis.has_node("PistonStage_0") and pvis.has_node("PistonStage_1") and pvis.has_node("PistonRod"),
		"El pistón debe tener 2 etapas telescópicas intermedias y vástago")
	SuspensionMeshBuilder.update_telescopic_piston(pvis, 0.90, 0.08)
	var y0: float = (pvis.get_node("PistonStage_0") as Node3D).position.y
	var y1: float = (pvis.get_node("PistonStage_1") as Node3D).position.y
	var yr: float = (pvis.get_node("PistonRod") as Node3D).position.y
	assert(y0 < y1 and y1 < yr, "Las etapas telescópicas deben escalonarse progresivamente (%.2f < %.2f < %.2f)" % [y0, y1, yr])
	assert((y1 - y0) < 0.35 and (yr - y1) < 0.40, "Las etapas deben solapar sin huecos al estirar 0.90m")
	pvis.free()
	print("   ✅ Pistón telescópico multietapa verificado sin huecos (y0=%.2f, y1=%.2f, yr=%.2f)" % [y0, y1, yr])

func _test_inter_island_data_bridge() -> void:
	var world := Node3D.new()
	root.add_child(world)

	var ground := StaticBody3D.new()
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(30.0, 1.0, 60.0)
	gcol.shape = gbox
	ground.add_child(gcol)
	ground.position = Vector3(0.0, -0.5, -15.0)
	world.add_child(ground)

	var graph := VehicleGraph.new()
	# Isla A (principal, 8 piezas): chasis + V-Engine + 4 ruedas + Conector 376 en (0, 6, 0)
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 1, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(260, Vector3i(0, 3, 3), 1, 0)))
	assert(graph.add_part(PartConfig.make(376, Vector3i(0, 6, 0), 0, 0))) # Conector A
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, -3), 1, 0, 7)))
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, 3), 1, 0, 7)))
	for wx in [-3, 3]:
		assert(graph.add_part(PartConfig.make(135, Vector3i(wx, 3, -3), 1, 0)))
		assert(graph.add_part(PartConfig.make(135, Vector3i(wx, 3, 3), 1, 0)))

	# Isla B (remolque separado en Z=12, 4 piezas): bloque + eje + 2 ruedas + Conector 376 en (0, 6, 12)
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 12), 1, 0)))
	assert(graph.add_part(PartConfig.make(376, Vector3i(0, 6, 12), 0, 0))) # Conector B
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, 12), 1, 0, 7)))
	assert(graph.add_part(PartConfig.make(135, Vector3i(-3, 3, 12), 1, 0)))
	assert(graph.add_part(PartConfig.make(135, Vector3i(3, 3, 12), 1, 0)))

	# Conectar ambos 376 con manguera DATA_BUS
	assert(graph.add_hose_link(Vector3i(0, 6, 0), "data_bus", Vector3i(0, 6, 12), "data_bus", PartPortSpec.PortType.DATA_BUS))

	var islands := graph.get_connected_components()
	assert(islands.size() == 2, "Deben existir 2 islas físicas separadas")
	var linked := DataBridgeSolver.get_data_linked_island_indices(islands, graph.hose_links)
	assert(linked.has(1), "Isla B (índice 1) debe quedar enlazada por DATA_BUS")

	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	assert(spawner.spawn_from_graph(graph, Vector3(0.0, 0.55, 0.0)))
	assert(spawner.drive_controller.relay_traction_joints.size() == 2,
		"Las 2 ruedas de la Isla B deben recibir retransmisión de tracción (obtenido %d)" % spawner.drive_controller.relay_traction_joints.size())
	assert(spawner.drive_controller.relay_steer_joints.size() == 2,
		"Las 2 ruedas de la Isla B deben recibir retransmisión de dirección (obtenido %d)" % spawner.drive_controller.relay_steer_joints.size())
	assert(spawner.drive_controller.dynamic_hoses.size() == 1,
		"La manguera DATA_BUS entre islas debe ser dinámica (obtenido %d)" % spawner.drive_controller.dynamic_hoses.size())
	assert(spawner.vehicle_root.has_node("DataBridgeHose"), "Debe generar manguera visual DataBridgeHose entre islas")

	# Acelerar y girar desde la Isla A y verificar que la Isla B avanza Y gira sus manguetas!
	for _s in range(10):
		await physics_frame
	var island_b := spawner.vehicle_root.get_node("Island_1") as RigidBody3D
	var knuckle_b0 := spawner.vehicle_root.get_node("SecKnuckle_1_0") as RigidBody3D
	var b_start_z: float = island_b.global_position.z
	spawner.drive_controller.control_override_active = true
	spawner.drive_controller.override_throttle = 1.0
	spawner.drive_controller.override_steer = 1.0
	for _t in range(90):
		await physics_frame
	var b_delta_z: float = b_start_z - island_b.global_position.z
	assert(b_delta_z > 0.5, "La Isla B enlazada por Conector de Datos debe avanzar (ΔZ=%.2fm)" % b_delta_z)
	var steer_rel: Transform3D = island_b.global_transform.affine_inverse() * knuckle_b0.global_transform
	var steer_deg: float = absf(rad_to_deg(steer_rel.basis.get_euler().y))
	assert(steer_deg > 10.0, "La mangueta SecKnuckle_1_0 de Isla B debe girar >10° (obtenido %.1f°)" % steer_deg)
	var dh_last_b: Vector3 = spawner.drive_controller.dynamic_hoses[0].get("last_b", Vector3.ZERO)
	assert(dh_last_b.distance_to(island_b.global_position) < 2.0,
		"DataBridgeHose debe seguir a Isla B en movimiento (dist=%.2fm)" % dh_last_b.distance_to(island_b.global_position))

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Conector de Datos entre Islas (376) + Manguera DATA_BUS")
	print("- Evento: Isla A transmitió tracción y dirección a Isla B separada vía manguera DATA_BUS")
	print("- Qué pasó: Isla B avanzó ΔZ=%.2fm, mangueta giró %.1f° y DataBridgeHose siguió a los cuerpos" % [b_delta_z, steer_deg])
	print("- Por qué pasó: Knuckle+SteerJoint en Isla B y mangueras dinámicas en DriveController sincronizaron física y visual")
	print("================================================================================")
	world.queue_free()
