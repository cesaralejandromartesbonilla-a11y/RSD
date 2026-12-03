## test_bluetooth_torque_prevention.gd
## TDD Test para verificar la erradicación total del "Torque a Bluetooth" en RSD.
##
## Casos probados:
## 1. Rueda y engranaje en ejes paralelos separados en Z (caso de las imágenes del usuario): CERO par.
## 2. Engranajes cónicos a 90° separados a lo largo del eje (> 3 micro-voxeles): CERO engranado.
## 3. Rueda separada en el aire de un eje sin contacto físico: CERO par.
## 4. Rueda orientada perpendicularmente al eje: CERO par.
## 5. Rueda debidamente montada coaxialmente en su eje: SÍ recibe par legítimo.

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const GearsAnalyzer = preload("res://core/gears_analyzer.gd")

func _init() -> void:
	print("\n=== RSD Bluetooth Torque Prevention Tests ===")

	_test_parallel_axle_separation()
	_test_distant_90deg_bevel_gears()
	_test_air_gap_axle_to_wheel()
	_test_perpendicular_wheel_to_axle()
	_test_legitimate_coaxial_drive()

	print("\n=== Todos los tests de prevención de Torque a Bluetooth pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_parallel_axle_separation() -> void:
	print("\n[1] Verificando que una rueda no recibe torque de un engranaje en un eje paralelo separado en Z...")
	# Motor en (0, 3, 0) EAST alimentando un eje en (0, 3, 3) con engranaje 8T en (6, 3, 3)
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST)
	var axle_driving := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(3, 3, 0), PartEnums.PartDirection.EAST, 0, 7)
	var gear_driving := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(6, 3, 0), PartEnums.PartDirection.EAST)

	# Rueda en (6, 3, 3) EAST (separada 3 micro-voxeles en Z, en un eje distinto)
	var wheel_disconnected := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(6, 3, 3), PartEnums.PartDirection.EAST)

	var res := PowertrainSolver.solve([motor, axle_driving, gear_driving], [wheel_disconnected])
	assert(res.has_engine, "Debe detectar motor")
	assert(res.powered_wheel_indices.is_empty(), "La rueda en eje paralelo NO debe recibir torque a bluetooth")
	assert(res.total_torque == 0.0, "Torque debe ser 0.0 Nm")
	assert(res.powertrain_summary.contains("sin tracción"), "Debe alertar 'sin tracción'")
	print("   ✅ Rueda en eje paralelo separada en Z ignorada correctamente (0 Nm)")

func _test_distant_90deg_bevel_gears() -> void:
	print("\n[2] Verificando que engranajes a 90° no engranan a través de distancias lejanas...")
	# Engranaje 40T en (0, 0, 0) NORTH (+Z)
	var g40 := PartConfig.make(PartEnums.PartType.PART_GEAR_40, Vector3i(0, 0, 0), PartEnums.PartDirection.NORTH)
	# Engranaje 8T a 90° desplazado 8 micro-voxeles a lo largo del eje lateral X (fuera del radio 5 del 40T)
	var g8_far_x := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(8, 0, 0), PartEnums.PartDirection.EAST)
	assert(not GearsAnalyzer.can_mesh(g40, g8_far_x), "Engranaje 8T a distancia 8 en X no debe engranar con 40T en X=0")

	# Engranaje 8T a 90° desplazado 9 micro-voxeles
	var g8_very_far := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(9, 0, 3), PartEnums.PartDirection.EAST)
	assert(not GearsAnalyzer.can_mesh(g40, g8_very_far), "Engranaje 8T a distancia 9 en X no debe engranar")

	# Dos engranajes 40T (radio 5) a 90° en su paso legítimo (distancia 5 en X y Z) DEBEN engranar (caso imagen 2)
	var g40_mesh := PartConfig.make(PartEnums.PartType.PART_GEAR_40, Vector3i(5, 0, 5), PartEnums.PartDirection.EAST)
	assert(GearsAnalyzer.can_mesh(g40, g40_mesh), "Engranajes 40T a 90° en su radio de paso legítimo deben engranar")

	# Dos engranajes 8T (radio 1) a distancia 3 en micro-voxeles NO DEBEN engranar (Cero torque bluetooth, caso imagen 1)
	var g8_a := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 0), PartEnums.PartDirection.NORTH)
	var g8_b := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(3, 0, 3), PartEnums.PartDirection.EAST)
	assert(not GearsAnalyzer.can_mesh(g8_a, g8_b), "Engranajes 8T separados por aire a distancia 3 no deben engranar a bluetooth")

	print("   ✅ Engranado a 90° validado estrictamente según radios físicos (cero torque a bluetooth)")

func _test_air_gap_axle_to_wheel() -> void:
	print("\n[3] Verificando que una rueda separada en el aire sin eje pasante no recibe par...")
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i.ZERO, PartEnums.PartDirection.EAST)
	var short_axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i.ZERO, PartEnums.PartDirection.EAST, 0, 3)
	# Rueda a distancia 9 en X (separada por 6 micro-voxeles de aire)
	var wheel_far := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(9, 0, 0), PartEnums.PartDirection.EAST)

	var res := PowertrainSolver.solve([motor, short_axle], [wheel_far])
	assert(res.powered_wheel_indices.is_empty(), "Rueda separada en el aire no debe recibir par")
	print("   ✅ Rueda separada por aire no recibe par")

func _test_perpendicular_wheel_to_axle() -> void:
	print("\n[4] Verificando que una rueda orientada perpendicularmente a su eje no recibe tracción...")
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i.ZERO, PartEnums.PartDirection.EAST)
	var axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(3, 0, 0), PartEnums.PartDirection.EAST, 0, 3)
	# Rueda orientada a NORTH (0) mientras el eje es EAST (1)
	var wheel_perp := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 0, 0), PartEnums.PartDirection.NORTH)

	var res := PowertrainSolver.solve([motor, axle], [wheel_perp])
	assert(res.powered_wheel_indices.is_empty(), "Rueda perpendicular no debe recibir par del eje")
	print("   ✅ Rueda perpendicular al eje ignorada correctamente")

func _test_legitimate_coaxial_drive() -> void:
	print("\n[5] Verificando que una rueda correctamente montada en un eje coaxial sí recibe par legítimo...")
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i.ZERO, PartEnums.PartDirection.EAST)
	var axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(3, 0, 0), PartEnums.PartDirection.EAST, 0, 5)
	var wheel := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 0, 0), PartEnums.PartDirection.EAST)

	var res := PowertrainSolver.solve([motor, axle], [wheel])
	assert(res.powered_wheel_indices.size() == 1, "Rueda montada coaxialmente debe estar energizada")
	assert(res.total_torque == 20.0, "Par de 20 Nm entregado legítimamente")
	print("   ✅ Rueda coaxial legítima energizada con 20 Nm")
