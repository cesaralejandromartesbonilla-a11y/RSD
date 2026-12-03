## test_microvoxels_powertrain.gd
## TDD Test para la Adaptación Cinemática y Coaxial en micro-voxeles.
##
## Verifica:
## 1. Distancias discretas de engranado a escala de micro-voxeles en GearsAnalyzer.
## 2. Motor con eje coaxial pasante o conectado a su salida.
## 3. Reducción 3:1 con Gear 8 y Gear 24 a distancia 6 micro-voxeles.
## 4. Eje de longitud 5 atravesando el núcleo hueco de Gear 24 acoplado 1:1.
## 5. Ruedas en bujes de micro-voxeles conectadas al eje y energizadas con ratio 3.0.
## 6. Eje atravesando directamente un motor energizando ruedas coaxiales con ratio 1.0.

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const GearsAnalyzer = preload("res://core/gears_analyzer.gd")

func _init() -> void:
	print("\n=== RSD Micro-Voxels Powertrain & Coaxial Tests ===\n")
	_test_gear_mesh_distances()
	_test_motor_coaxial_axle()
	_test_gear_reduction_and_concentric_axle()
	_test_coaxial_motor_direct_drive()
	print("\n=== Todos los tests de powertrain micro-voxeles pasaron exitosamente ✅ ===\n")
	quit(0)

func _test_gear_mesh_distances() -> void:
	print("[1] Verificando distancias de engranado a escala de micro-voxeles (GearsAnalyzer)...")
	var dist_8_8: int = GearsAnalyzer.get_mesh_distance(PartEnums.PartType.PART_GEAR_8, PartEnums.PartType.PART_GEAR_8)
	assert(dist_8_8 == 3, "Gear 8 ↔ Gear 8 debe ser 3 micro-voxeles (obtenido: %d)" % dist_8_8)

	var dist_8_24: int = GearsAnalyzer.get_mesh_distance(PartEnums.PartType.PART_GEAR_8, PartEnums.PartType.PART_GEAR_24)
	assert(dist_8_24 == 6, "Gear 8 ↔ Gear 24 debe ser 6 micro-voxeles (obtenido: %d)" % dist_8_24)

	var dist_24_24: int = GearsAnalyzer.get_mesh_distance(PartEnums.PartType.PART_GEAR_24, PartEnums.PartType.PART_GEAR_24)
	assert(dist_24_24 == 9, "Gear 24 ↔ Gear 24 debe ser 9 micro-voxeles (obtenido: %d)" % dist_24_24)

	# Verificar que dos engranajes a distancia 6 micro-voxeles engranan
	var g8 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 0), PartEnums.PartDirection.EAST)
	var g24 := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(0, 0, 6), PartEnums.PartDirection.EAST)
	assert(GearsAnalyzer.can_mesh(g8, g24), "Gear 8 en (0,0,0) y Gear 24 en (0,0,6) deben engranar")

	print("   ✅ Distancias de engranado escaladas correctamente: 8↔8 = 3, 8↔24 = 6, 24↔24 = 9")

func _test_motor_coaxial_axle() -> void:
	print("\n[2] Verificando eje coaxial que atraviesa un motor o conecta a su cara frontal...")
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i.ZERO, PartEnums.PartDirection.EAST)
	
	# Eje pasante a través del motor
	var axle_through := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i.ZERO, PartEnums.PartDirection.EAST, 0, 5)
	var res_through := PowertrainSolver.solve([motor, axle_through], [])
	assert(res_through.has_engine, "Debe detectar motor")
	assert(res_through.gear_speeds.has(axle_through), "Eje pasante a través del motor debe estar energizado")
	assert(is_equal_approx(res_through.gear_speeds[axle_through], 1.0), "Eje pasante debe girar a velocidad 1.0")

	# Eje conectado a la cara de salida del motor (a distancia 3 micro-voxeles hacia EAST)
	var axle_front := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(3, 0, 0), PartEnums.PartDirection.EAST, 0, 3)
	var res_front := PowertrainSolver.solve([motor, axle_front], [])
	assert(res_front.gear_speeds.has(axle_front), "Eje en la cara frontal del motor debe estar energizado")
	assert(is_equal_approx(res_front.gear_speeds[axle_front], 1.0), "Eje frontal debe girar a velocidad 1.0")
	print("   ✅ Ejes conectados al motor (coaxial pasante y cara frontal) energizados 1:1")

func _test_gear_reduction_and_concentric_axle() -> void:
	print("\n[3] Verificando Reducción 3:1 (G8 -> G24) con eje pasante de 5 voxeles y ruedas...")
	# Motor en (-3, 0, 0) EAST conectando a Gear 8 en (0, 0, 0) EAST
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(-3, 0, 0), PartEnums.PartDirection.EAST)
	var g8 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 0), PartEnums.PartDirection.EAST)
	
	# Gear 24 en (0, 0, 6) EAST (distancia 6 micro-voxeles perpendicular a X)
	var g24 := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(0, 0, 6), PartEnums.PartDirection.EAST)

	# Eje de longitud 5 pasando por el orificio de Gear 24 en (0, 0, 6) EAST
	var axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 0, 6), PartEnums.PartDirection.EAST, 0, 5)

	# Ruedas a los lados del eje en (-3, 0, 6) y (3, 0, 6)
	var wheel_l := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-3, 0, 6), PartEnums.PartDirection.EAST)
	var wheel_r := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 0, 6), PartEnums.PartDirection.EAST)

	var res := PowertrainSolver.solve([motor, g8, g24, axle], [wheel_l, wheel_r])

	assert(res.has_engine, "Debe tener motor")
	assert(res.gear_speeds.has(g8), "G8 debe estar energizado")
	assert(res.gear_speeds.has(g24), "G24 debe estar energizado")
	assert(res.gear_speeds.has(axle), "Eje que atraviesa G24 debe estar energizado")
	
	# Ratio de reducción 3:1 -> G24 gira a 1/3 de velocidad y ratio 3.0
	assert(is_equal_approx(absf(res.gear_speeds[g24]), 1.0 / 3.0), "G24 debe girar a 1/3 de velocidad")
	assert(is_equal_approx(res.gear_speeds[axle], res.gear_speeds[g24]), "Eje pasante debe girar exactamente a la misma velocidad que G24")

	# Ruedas energizadas con ratio 3.0
	assert(res.powered_wheel_indices.size() == 2, "Ambas ruedas deben estar energizadas (obtenidas: %d)" % res.powered_wheel_indices.size())
	assert(is_equal_approx(res.total_ratio, 3.0), "Ratio total debe ser 3.0 (Reducción 3:1)")
	assert(is_equal_approx(res.total_torque, 60.0), "Torque total debe ser 20 * 3 = 60 Nm")
	print("   ✅ Reducción 3:1 y acoplamiento coaxial 1:1 en G24 con eje pasante de 5 voxeles validada")

func _test_coaxial_motor_direct_drive() -> void:
	print("\n[4] Verificando transmisión directa 1:1 con eje pasando por motor hacia ruedas...")
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i.ZERO, PartEnums.PartDirection.EAST)
	var axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i.ZERO, PartEnums.PartDirection.EAST, 0, 5)
	var wheel_l := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-3, 0, 0), PartEnums.PartDirection.EAST)
	var wheel_r := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 0, 0), PartEnums.PartDirection.EAST)

	var res := PowertrainSolver.solve([motor, axle], [wheel_l, wheel_r])
	assert(res.has_engine, "Debe tener motor")
	assert(res.powered_wheel_indices.size() == 2, "Ambas ruedas deben estar energizadas directamente")
	assert(is_equal_approx(res.total_ratio, 1.0), "Ratio debe ser 1.0")
	assert(is_equal_approx(res.total_torque, 20.0), "Torque debe ser 20.0 Nm")
	print("   ✅ Motor con eje pasante alimentando ruedas directamente 1:1 validado")
