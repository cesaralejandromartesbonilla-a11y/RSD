extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")

func _init() -> void:
	print("\n=== RSD Powertrain & Gear Ratio Solver Test (Auténtico Screw Drivers) ===")

	var solver = PowertrainSolver

	# 1. Caso Ruedas Desconectadas (sin eje ni engranajes al motor) -> SIN TRACCIÓN
	var m1 := PartConfig.make(23, Vector3i(0, 3, 0), 0, 0)
	var w1 := PartConfig.make(26, Vector3i(-3, 3, -3), 3, 0)
	var w2 := PartConfig.make(26, Vector3i(3, 3, -3), 1, 0)
	var w3 := PartConfig.make(26, Vector3i(-3, 3, 3), 3, 0)
	var w4 := PartConfig.make(26, Vector3i(3, 3, 3), 1, 0)

	var parts_disconnected: Array[PartConfig] = [m1, w1, w2, w3, w4]
	var wheels: Array[PartConfig] = [w1, w2, w3, w4]

	var res_dis: PowertrainSolver.PowertrainResult = solver.solve(parts_disconnected, wheels)
	assert(res_dis.has_engine, "Debería detectar motor")
	assert(res_dis.powered_wheel_indices.is_empty(), "Sin conexión mecánica no debe haber ruedas motrices")
	assert(res_dis.total_torque == 0.0, "El par a las ruedas debe ser exactamente 0.0")
	assert(res_dis.powertrain_summary.contains("sin tracción"), "El resumen debe alertar sobre ruedas desconectadas")
	print("   ✅ Caso Desconectado (Auténtico Screw Drivers): 0 ruedas motrices, 0 Nm de par, HUD advertencia")

	# 2. Caso RWD Directo con Eje Mecánico: Motor -> Eje lateral -> Ruedas traseras
	var m_rwd := PartConfig.make(23, Vector3i(0, 3, 3), 1, 0)
	var ax_c  := PartConfig.make(15, Vector3i(0, 3, 3), 1, 0)
	var ax_l  := PartConfig.make(15, Vector3i(-3, 3, 3), 1, 0)
	var ax_r  := PartConfig.make(15, Vector3i(3, 3, 3), 1, 0)

	var parts_connected: Array[PartConfig] = [m_rwd, ax_c, ax_l, ax_r, w1, w2, w3, w4]
	var res_conn: PowertrainSolver.PowertrainResult = solver.solve(parts_connected, wheels)
	assert(res_conn.has_engine, "Debería tener motor")
	assert(res_conn.powered_wheel_indices.size() == 2, "Debe propulsar exactamente las 2 ruedas traseras")
	assert(res_conn.powered_wheel_indices.has(2) and res_conn.powered_wheel_indices.has(3), "Ruedas traseras 2 y 3")
	assert(res_conn.total_torque == 20.0, "Par de 20 Nm entregado a las ruedas motrices")
	print("   ✅ Caso RWD Conectado: 2 ruedas motrices traseras conectadas vía eje continuo")

	# 3. Caso Reducción: Motor -> Gear 8 (8T) -> Gear 24 (24T) -> Ruedas
	var g8 := PartConfig.make(21, Vector3i(0, 3, 3), 0, 0) # delante del motor
	var g24 := PartConfig.make(22, Vector3i(6, 3, 3), 0, 0) # a distancia 6 en X
	var w_driven := PartConfig.make(26, Vector3i(6, 3, 3), 0, 0)

	var parts_geared: Array[PartConfig] = [m1, g8, g24, w_driven]
	var wheels_geared: Array[PartConfig] = [w_driven]

	var res_geared: PowertrainSolver.PowertrainResult = solver.solve(parts_geared, wheels_geared)
	assert(res_geared.has_engine, "Debería detectar motor")
	assert(res_geared.has_gearbox, "Debería detectar gearbox")
	assert(is_equal_approx(res_geared.total_ratio, 3.0), "Ratio de Gear8 -> Gear24 debe ser 3.0 (24/8)")
	assert(res_geared.total_torque == 60.0, "Par multiplicado x3 = 60 Nm")
	print("   ✅ Caso Reducción Mecánica: Ratio %.1f:1 detectado con precisión (distancia 6 micro-voxeles)" % res_geared.total_ratio)

	# 4. Caso Overdrive: Motor -> Gear 24 (24T) -> Gear 8 (8T) -> Ruedas
	var g24_driver := PartConfig.make(22, Vector3i(0, 3, 3), 0, 0)
	var g8_driven  := PartConfig.make(21, Vector3i(6, 3, 3), 0, 0)
	var res_overdrive: PowertrainSolver.PowertrainResult = solver.solve([m1, g24_driver, g8_driven, w_driven], [w_driven])
	assert(is_equal_approx(res_overdrive.total_ratio, 8.0 / 24.0), "Ratio overdrive debe ser 0.333")
	print("   ✅ Caso Overdrive: Ratio %.2f:1 (Velocidad triple, marcha larga)" % res_overdrive.total_ratio)

	# 5. Caso Engranajes Adyacentes: Gear 8 (8T) ↔ Gear 8 (8T) a distancia 3 micro-voxeles
	var g8_a := PartConfig.make(21, Vector3i(0, 3, 3), 0, 0)
	var g8_b := PartConfig.make(21, Vector3i(3, 3, 3), 0, 0)
	var res_same: PowertrainSolver.PowertrainResult = solver.solve([m1, g8_a, g8_b, w_driven], [w_driven])
	assert(is_equal_approx(res_same.total_ratio, 1.0), "Ratio de 8T a 8T debe ser 1.0")
	assert(res_same.meshed_gear_count >= 1, "Deben estar acoplados a distancia 3")
	print("   ✅ Caso Engranajes Idénticos Adyacentes: Distancia 3 micro-voxeles acoplada con éxito")

	# Verificar velocidades angulares relativas de los engranajes
	assert(res_geared.gear_speeds.has(g8), "g8 debe estar en gear_speeds")
	assert(res_geared.gear_speeds.has(g24), "g24 debe estar en gear_speeds")
	var sp_g8: float = res_geared.gear_speeds[g8]
	var sp_g24: float = res_geared.gear_speeds[g24]
	assert(sp_g8 == 1.0, "g8 gira a velocidad 1.0")
	assert(is_equal_approx(sp_g24, -1.0 / 3.0), "g24 gira en sentido opuesto a 1/3 de velocidad (%.3f)" % sp_g24)
	print("   ✅ Animación cinemática: Gear 8 gira a %.2f vs Gear 24 a %.2f (sentido opuesto y velocidad reducida)" % [sp_g8, sp_g24])

	print("\n=== Todos los tests de tren motriz pasaron exitosamente ✅ ===")
	quit()
