## test_vehicle_validator.gd
## Banco de pruebas TDD para VehicleValidator (Pre-Drive Stage & Checklist).

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const VehicleValidator = preload("res://core/vehicle_validator.gd")

func _init() -> void:
	print("\n=== RSD Vehicle Validator & Pre-Drive Checklist Tests ===\n")

	_test_valid_vehicle()
	_test_floating_gear_detection()
	_test_floating_wheel_detection()
	_test_loose_parts_detection_and_pruning()
	_test_is_part_connected_to_graph()

	print("\n=== Todos los tests de VehicleValidator pasaron exitosamente ✅ ===\n")
	quit(0)

func _test_valid_vehicle() -> void:
	print("[1] Verificando vehículo completo y válido...")
	var graph: Node = VehicleGraphScript.new()

	# Chasis, motor, eje pasante largo (9 voxeles), engranaje montado en el eje, ruedas
	var b1 := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0)
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 6, 0), PartEnums.PartDirection.EAST, 0)
	var axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0)
	axle.length_in_voxels = 13 # De x = -6 a x = +6 (atraviesa el orificio central de ambas ruedas)
	var gear := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(3, 3, 0), PartEnums.PartDirection.EAST, 0)
	var w1 := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(6, 3, 0), PartEnums.PartDirection.EAST, 0)
	var w2 := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-6, 3, 0), PartEnums.PartDirection.EAST, 0)

	assert(graph.add_part(b1))
	assert(graph.add_part(motor))
	assert(graph.add_part(axle))
	assert(graph.add_part(gear))
	assert(graph.add_part(w1))
	assert(graph.add_part(w2))

	var report := VehicleValidator.validate(graph)
	assert(report.is_valid, "El vehículo completo debe ser válido")
	assert(report.loose_parts.is_empty(), "No debe haber piezas sueltas")
	assert(report.unmounted_gears.is_empty(), "El engranaje está montado en el eje, no debe ser unmounted")
	assert(report.has_motor, "Debe tener motor")
	assert(report.has_wheels, "Debe tener ruedas")

	graph.free()
	print("   ✅ Vehículo válido detectado correctamente")

func _test_floating_gear_detection() -> void:
	print("\n[2] Verificando detección de engranajes flotantes sin eje...")
	var graph: Node = VehicleGraphScript.new()

	# Bloque chasis y engranaje pegado al lateral pero SIN eje
	var b1 := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0)
	var floating_gear := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(0, 3, 3), PartEnums.PartDirection.EAST, 0)

	assert(graph.add_part(b1))
	assert(graph.add_part(floating_gear))

	var report := VehicleValidator.validate(graph)
	assert(not report.unmounted_gears.is_empty(), "Debe detectar el engranaje como flotante/sin eje")
	assert(report.unmounted_gears[0] == floating_gear, "El engranaje flotante debe ser floating_gear")
	assert(report.has_blocking_issues(), "Engranaje flotante debe ser un issue bloqueante")

	graph.free()
	print("   ✅ Engranaje flotante sin eje detectado exitosamente")

func _test_floating_wheel_detection() -> void:
	print("\n[3] Verificando seguro de ruedas (detección de ruedas sin eje / soldadas a chasis)...")
	var graph: Node = VehicleGraphScript.new()

	# Chasis y rueda pegada al lateral pero SIN eje
	var b1 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0)
	var floating_wheel := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 3, 0), PartEnums.PartDirection.EAST, 0)

	assert(graph.add_part(b1))
	assert(graph.add_part(floating_wheel))

	var report := VehicleValidator.validate(graph)
	assert(not report.unmounted_wheels.is_empty(), "Debe detectar la rueda como flotante/sin eje de montaje")
	assert(report.unmounted_wheels[0] == floating_wheel, "La rueda flotante debe ser floating_wheel")
	assert(report.has_blocking_issues(), "Rueda sin eje debe ser un issue que avisa desprendimiento")

	# Ahora añadir un eje pasante que la monte
	var axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0, 7)
	# Reconstruir con eje
	graph.clear()
	assert(graph.add_part(b1))
	assert(graph.add_part(axle))
	assert(graph.add_part(floating_wheel))

	var report_mounted := VehicleValidator.validate(graph)
	assert(report_mounted.unmounted_wheels.is_empty(), "Con eje de montaje, la rueda no debe ser unmounted")

	graph.free()
	print("   ✅ Seguro de ruedas validado exitosamente")

func _test_loose_parts_detection_and_pruning() -> void:
	print("\n[3] Verificando detección y poda automática de piezas sueltas (islas)...")
	var graph: Node = VehicleGraphScript.new()

	var b1 := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0)
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 6, 0), PartEnums.PartDirection.EAST, 0)
	# Pieza suelta a 20 micro-voxeles de distancia
	var loose_block := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(30, 3, 0), PartEnums.PartDirection.EAST, 0)

	assert(graph.add_part(b1))
	assert(graph.add_part(motor))
	assert(graph.add_part(loose_block))

	var report_before := VehicleValidator.validate(graph)
	assert(report_before.loose_parts.size() == 1, "Debe detectar 1 pieza suelta")
	assert(report_before.loose_parts[0] == loose_block, "La pieza suelta debe ser loose_block")

	# Podar piezas sueltas
	var pruned: Array[PartConfig] = graph.prune_loose_parts()
	assert(pruned.size() == 1, "Debe haber podado 1 pieza suelta")
	assert(pruned[0] == loose_block, "La pieza podada debe ser loose_block")

	var report_after := VehicleValidator.validate(graph)
	assert(report_after.loose_parts.is_empty(), "Después de podar no debe haber piezas sueltas")
	assert(graph.part_count() == 2, "Deben quedar 2 piezas en el chasis principal")

	graph.free()
	print("   ✅ Detección y poda de piezas sueltas validada exitosamente")

func _test_is_part_connected_to_graph() -> void:
	print("\n[4] Verificando is_part_connected_to_graph para evitar colocar piezas flotantes...")
	var graph: Node = VehicleGraphScript.new()

	# En grafo vacío, la primera pieza se permite colocar
	var b1 := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0)
	assert(graph.is_part_connected_to_graph(b1), "Primera pieza en grafo vacío debe retornar true")
	assert(graph.add_part(b1))

	# Pieza adyacente contigua -> true
	var b2_adjacent := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(3, 3, 0), PartEnums.PartDirection.EAST, 0)
	assert(graph.is_part_connected_to_graph(b2_adjacent), "Pieza adyacente debe retornar true")

	# Pieza flotando en el aire sin tocar nada -> false
	var b3_floating := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(30, 30, 30), PartEnums.PartDirection.EAST, 0)
	assert(not graph.is_part_connected_to_graph(b3_floating), "Pieza flotando a distancia debe retornar false")

	graph.free()
	print("   ✅ is_part_connected_to_graph validado exitosamente")
