extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const GearsAnalyzer = preload("res://core/gears_analyzer.gd")

func _init() -> void:
	print("\n=== Test Exhaustivo de Engranajes a 90° y Tren Motriz RSD ===")

	# 1. Test Geometría de engranado a 90° (Eje Z vs Eje X en micro-voxeles con radios físicos)
	var g8_z := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 0), 0)
	
	# Engranajes 8T (radio 1) en contacto de paso físico (1 a 2 micro-voxeles)
	var g8_x_contact := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(1, 0, 1), 1)
	assert(GearsAnalyzer.can_mesh(g8_z, g8_x_contact), "Engranajes 8T a 90° en contacto de dientes deben engranar")

	# Engranajes 8T a distancia 3 en micro-voxeles (CERO torque a bluetooth, caso de la imagen 1)
	var g8_x_bluetooth := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(3, 0, 3), 1)
	assert(not GearsAnalyzer.can_mesh(g8_z, g8_x_bluetooth), "Engranajes 8T separados por aire (3 voxeles) NO deben transmitir torque a bluetooth")

	# Engranajes 40T (radio 5) acoplados en su paso a 90° a distancia 5 (caso de la imagen 2)
	var g40_z := PartConfig.make(PartEnums.PartType.PART_GEAR_40, Vector3i(0, 0, 0), 0)
	var g40_x := PartConfig.make(PartEnums.PartType.PART_GEAR_40, Vector3i(5, 0, 5), 1)
	assert(GearsAnalyzer.can_mesh(g40_z, g40_x), "Dos engranajes 40T a 90° en su radio de paso (distancia 5) DEBEN engranar legítimamente")

	# Engranajes 24T (radio 3) acoplados a distancia 3
	var g24_z := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(0, 0, 0), 0)
	var g24_x := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(3, 0, 3), 1)
	assert(GearsAnalyzer.can_mesh(g24_z, g24_x), "Dos engranajes 24T a 90° a distancia 3 deben engranar")

	var g8_far := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(9, 0, 3), 1)
	assert(not GearsAnalyzer.can_mesh(g8_z, g8_far), "Engranajes a 90° lejanos no deben engranar")

	var g8_diff_y := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(1, 3, 1), 1)
	assert(not GearsAnalyzer.can_mesh(g8_z, g8_diff_y), "Engranajes a 90° en distinto nivel Y no deben engranar")
	print("   ✅ 1. Reglas geométricas a 90° validadas con radios físicos reales")

	# 2. Test Reducción 3.0:1 a 90° (Motor Z -> Engranajes 90° -> Eje X -> Ruedas)
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 0, 0), 0)
	var g_out_8 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 3), 0)
	var g_trans_24 := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(0, 0, 6), 1)
	var axle_c := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 0, 6), 1)
	var axle_l := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(-3, 0, 6), 1)
	var axle_r := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(3, 0, 6), 1)
	var wheel_l := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-6, 0, 6), 1)
	var wheel_r := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(6, 0, 6), 1)

	var res_red := PowertrainSolver.solve([motor, g_out_8, g_trans_24, axle_c, axle_l, axle_r], [wheel_l, wheel_r])
	assert(res_red.has_engine and res_red.powered_wheel_indices.size() == 2)
	assert(is_equal_approx(res_red.total_ratio, 3.0))
	assert(res_red.total_torque == 60.0)
	print("   ✅ 2. Reducción 3.0:1 a 90° (Torque 60 Nm, 2WD)")

	# 3. Test Directa 1.0:1 a 90° (Gear 8 a Gear 8 en contacto de paso)
	var g_trans_8 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(1, 0, 4), 1)
	var axle_dir_c := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(1, 0, 4), 1)
	var axle_dir_l := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(-2, 0, 4), 1)
	var axle_dir_r := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(4, 0, 4), 1)
	var wheel_dir_l := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-5, 0, 4), 1)
	var wheel_dir_r := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(7, 0, 4), 1)
	var res_dir := PowertrainSolver.solve([motor, g_out_8, g_trans_8, axle_dir_c, axle_dir_l, axle_dir_r], [wheel_dir_l, wheel_dir_r])
	assert(res_dir.has_engine and res_dir.powered_wheel_indices.size() == 2)
	assert(is_equal_approx(res_dir.total_ratio, 1.0))
	assert(res_dir.total_torque == 20.0)
	print("   ✅ 3. Directa 1.0:1 a 90° (Torque 20 Nm, 2WD)")

	# 4. Test Overdrive 0.33:1 a 90° (Gear 24 a Gear 8)
	var g_out_24 := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(0, 0, 3), 0)
	var g_trans_od_8 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 4), 1)
	var axle_od_c := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 0, 4), 1)
	var axle_od_l := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(-3, 0, 4), 1)
	var axle_od_r := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(3, 0, 4), 1)
	var wheel_od_l := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-6, 0, 4), 1)
	var wheel_od_r := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(6, 0, 4), 1)
	var res_od := PowertrainSolver.solve([motor, g_out_24, g_trans_od_8, axle_od_c, axle_od_l, axle_od_r], [wheel_od_l, wheel_od_r])
	assert(res_od.has_engine and res_od.powered_wheel_indices.size() == 2)
	assert(is_equal_approx(res_od.total_ratio, 8.0 / 24.0))
	assert(is_equal_approx(res_od.total_torque, 20.0 * (8.0 / 24.0)))
	print("   ✅ 4. Overdrive 0.33:1 a 90° (Velocidad ×3, 2WD)")

	# 5. Test Engranajes Desconectados (Cero giro 'a blutu')
	var disconnected_gear := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(15, 15, 15), 0)
	assert(not res_red.gear_speeds.has(disconnected_gear))
	var disc_mult: float = res_red.gear_speeds.get(disconnected_gear, 0.0)
	assert(disc_mult == 0.0)
	print("   ✅ 5. Piezas desconectadas: velocidad 0.0 estricta")

	print("\n=== Todos los tests pasaron exitosamente (100%) ✅ ===\n")
	quit()
