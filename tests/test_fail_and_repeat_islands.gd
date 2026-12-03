## test_fail_and_repeat_islands.gd
## Banco de pruebas TDD para el principio "Déjame fallar y repetir":
## Las piezas sin eje de montaje (engranajes o ruedas) NO se podan ni impiden la conducción;
## se desprenden automáticamente como cuerpos físicos independientes (islas) que caen al suelo.

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const VehicleValidator = preload("res://core/vehicle_validator.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD 'Déjame Fallar y Repetir': Pruebas de Desprendimiento de Islas ===\n")

	_test_unmounted_gear_becomes_island()
	_test_unmounted_wheel_becomes_island()
	_test_multiple_loose_islands_no_prune()

	print("\n=== Todas las pruebas de 'Déjame Fallar y Repetir' pasaron exitosamente ✅ ===\n")
	quit(0)

func _test_unmounted_gear_becomes_island() -> void:
	print("[1] Verificando que un engranaje sin eje se desprende como isla física...")
	var graph: Node = VehicleGraphScript.new()
	var spawner: VehicleSpawner = VehicleSpawnerScript.new()
	root.add_child(spawner)

	# Chasis con viga y motor
	var b1 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0)
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 6, 0), PartEnums.PartDirection.EAST, 0)
	# Engranaje pegado al lateral de la viga pero SIN eje pasante
	var loose_gear := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(0, 3, 3), PartEnums.PartDirection.EAST, 0)

	assert(graph.add_part(b1))
	assert(graph.add_part(motor))
	assert(graph.add_part(loose_gear))

	# Validar reporte
	var report := VehicleValidator.validate(graph)
	assert(not report.unmounted_gears.is_empty(), "El validador debe reportar el engranaje sin eje")
	assert(report.has_blocking_issues(), "Debe marcar issue para avisar al jugador")

	# Verificar que el grafo lo aísla en una isla secundaria
	var islands: Array = graph.get_connected_components()
	assert(islands.size() == 2, "El engranaje sin eje debe formar una isla secundaria (componente 2)")
	assert(islands[0].size() == 2, "La isla principal contiene chasis + motor")
	assert(islands[1].size() == 1, "La isla secundaria contiene el engranaje suelto")

	# Spawnear en modo DRIVE: NO se debe podar
	var ok: bool = spawner.spawn_from_graph(graph, Vector3(0, 0, 0))
	assert(ok, "spawn_from_graph debe instanciar la física exitosamente")
	assert(spawner.chassis != null, "Chassis principal debe existir")

	var sec_body := spawner.vehicle_root.get_node_or_null("Island_1") as RigidBody3D
	assert(sec_body != null, "Island_1 (engranaje) debe existir como RigidBody3D independiente")
	assert(sec_body.can_sleep == false, "Island_1 debe tener física activa para caer por gravedad")

	# Verificar excepción mutua de colisión
	assert(spawner.chassis.get_collision_exceptions().has(sec_body), "Chasis debe tener excepción de colisión con Island_1")
	assert(sec_body.get_collision_exceptions().has(spawner.chassis), "Island_1 debe tener excepción de colisión con Chasis")

	# Verificar que la pieza NO fue borrada del grafo (para poder volver a BuildMode y arreglarla)
	assert(graph.has_part(loose_gear), "El engranaje NO debe ser podado del grafo del vehículo")

	spawner.despawn()
	spawner.queue_free()
	graph.free()
	print("   ✅ Engranaje sin eje desprendido como isla física sin podar el grafo")

func _test_unmounted_wheel_becomes_island() -> void:
	print("\n[2] Verificando seguro de rueda: rueda sin eje se desprende como isla rodante...")
	var graph: Node = VehicleGraphScript.new()
	var spawner: VehicleSpawner = VehicleSpawnerScript.new()
	root.add_child(spawner)

	var b1 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0)
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 6, 0), PartEnums.PartDirection.EAST, 0)
	# Rueda pegada al chasis SIN eje
	var loose_wheel := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(4, 3, 0), PartEnums.PartDirection.EAST, 0)

	assert(graph.add_part(b1))
	assert(graph.add_part(motor))
	assert(graph.add_part(loose_wheel))

	# Validar reporte
	var report := VehicleValidator.validate(graph)
	assert(not report.unmounted_wheels.is_empty(), "El validador debe reportar la rueda sin eje")
	assert(report.has_blocking_issues(), "Debe marcar issue de desprendimiento")

	# Grafo debe aislar la rueda
	var islands: Array = graph.get_connected_components()
	assert(islands.size() == 2, "La rueda sin eje debe constituir una isla independiente")

	# Spawnear en DRIVE
	var ok: bool = spawner.spawn_from_graph(graph, Vector3(0, 0, 0))
	assert(ok, "spawn_from_graph debe tener éxito")

	var wheel_body := spawner.vehicle_root.get_node_or_null("Island_1") as RigidBody3D
	assert(wheel_body != null, "Island_1 (rueda suelta) debe crearse como RigidBody3D")
	assert(wheel_body.mass == 16.0, "La rueda suelta debe tener masa propia de rueda (~16 kg)")
	assert(spawner.chassis.get_collision_exceptions().has(wheel_body), "Excepción mutua de colisión con chasis")

	# Verificar que el collider es cilíndrico
	var col_shape: CollisionShape3D = null
	for child in wheel_body.get_children():
		if child is CollisionShape3D:
			col_shape = child as CollisionShape3D
			break
	assert(col_shape != null, "Debe tener CollisionShape3D")
	assert(col_shape.shape is CylinderShape3D, "El collider de rueda suelta debe ser un CylinderShape3D")

	# El grafo conserva la rueda intacta
	assert(graph.has_part(loose_wheel), "La rueda NO debe ser podada del grafo")

	spawner.despawn()
	spawner.queue_free()
	graph.free()
	print("   ✅ Rueda sin eje desprendida como isla cilíndrica independiente")

func _test_multiple_loose_islands_no_prune() -> void:
	print("\n[3] Verificando múltiples islas sueltas simultáneas (engranaje + rueda flotantes)...")
	var graph: Node = VehicleGraphScript.new()
	var spawner: VehicleSpawner = VehicleSpawnerScript.new()
	root.add_child(spawner)

	var b1 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0)
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 6, 0), PartEnums.PartDirection.EAST, 0)
	var loose_gear := PartConfig.make(PartEnums.PartType.PART_GEAR_40, Vector3i(0, 3, 3), PartEnums.PartDirection.EAST, 0)
	var loose_wheel := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(4, 3, 0), PartEnums.PartDirection.EAST, 0)

	assert(graph.add_part(b1))
	assert(graph.add_part(motor))
	assert(graph.add_part(loose_gear))
	assert(graph.add_part(loose_wheel))

	var report := VehicleValidator.validate(graph)
	assert(report.unmounted_gears.size() == 1, "Debe detectar 1 engranaje sin eje")
	assert(report.unmounted_wheels.size() == 1, "Debe detectar 1 rueda sin eje")

	var islands: Array = graph.get_connected_components()
	assert(islands.size() == 3, "Debe haber 3 islas: 0=Chasis, 1=Engranaje, 2=Rueda")

	var ok: bool = spawner.spawn_from_graph(graph, Vector3(0, 0, 0))
	assert(ok, "Spawn múltiple de islas debe tener éxito")

	var body_gear := spawner.vehicle_root.get_node_or_null("Island_1") as RigidBody3D
	var body_wheel := spawner.vehicle_root.get_node_or_null("Island_2") as RigidBody3D
	assert(body_gear != null, "Island_1 debe existir")
	assert(body_wheel != null, "Island_2 debe existir")

	# Comprobar excepciones de colisión con el chasis
	assert(spawner.chassis.get_collision_exceptions().has(body_gear))
	assert(spawner.chassis.get_collision_exceptions().has(body_wheel))

	# Verificar que el grafo mantiene sus 4 piezas
	assert(graph.part_count() == 4, "El grafo mantiene las 4 piezas para el ciclo 'déjame fallar y repetir'")

	spawner.despawn()
	spawner.queue_free()
	graph.free()
	print("   ✅ Múltiples islas físicas desprendidas correctamente respetando el grafo original")
