extends SceneTree

const HarnessValidator = preload("res://tests/physical/harness_validator.gd")
const HarnessCollector = preload("res://tests/physical/harness_collector.gd")
const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")
const GoalArea3DScript = preload("res://tests/physical/goal_area_3d.gd")

func _init() -> void:
	print(">>> Verificando módulo Validador de Ensayos (harness_validator.gd)...")

	var validator := HarnessValidator.new()
	var collector := HarnessCollector.new()
	var goal_area := GoalArea3DScript.new()
	root.add_child(validator)
	root.add_child(collector)
	root.add_child(goal_area)

	# ──────────────────────────────────────────────────────────────────────────
	# CASO 1: Test Dinámico de Aceleración con Éxito (PASSED)
	# ──────────────────────────────────────────────────────────────────────────
	print("\n--- Caso 1: Test Dinámico con Éxito ---")
	var crit1 := HarnessContracts.TestCriteria.new()
	crit1.timeout_seconds = 5.0
	crit1.min_entry_speed = 10.0
	crit1.max_allowed_roll_deg = 25.0
	var prof1 := HarnessContracts.TestProfile.create("Auto_Normal", "user://test.rsd", HarnessContracts.TestType.DYNAMIC_ACCELERATION_STRAIGHT, crit1)

	var chassis1 := RigidBody3D.new()
	root.add_child(chassis1)
	collector.start_collection(chassis1)
	validator.arm_test(prof1, collector, goal_area)

	var result1_dict := {"res": null}
	validator.test_finished.connect(func(res): result1_dict["res"] = res, CONNECT_ONE_SHOT)

	# Simular llegada a meta con v=14.0 m/s y roll=2.0°
	goal_area.emit_signal("goal_entered", chassis1, {
		"speed_ms": 14.0,
		"roll_deg": 2.0,
		"pitch_deg": 0.5
	})

	assert(result1_dict["res"] != null, "Debe haber emitido test_finished")
	var r1: HarnessContracts.HarnessResult = result1_dict["res"]
	assert(r1.verdict == HarnessContracts.TestVerdict.PASSED, "Veredicto debe ser PASSED")
	print("   ✅ Caso 1 Veredicto: %s | %s" % [r1.verdict, r1.verdict_summary])

	# ──────────────────────────────────────────────────────────────────────────
	# CASO 2: Test Dinámico con Timeout (TIMEOUT)
	# ──────────────────────────────────────────────────────────────────────────
	print("\n--- Caso 2: Test Dinámico con Timeout ---")
	var crit2 := HarnessContracts.TestCriteria.new()
	crit2.timeout_seconds = 1.0 # 1 segundo límite
	var prof2 := HarnessContracts.TestProfile.create("Auto_Lento", "user://test2.rsd", HarnessContracts.TestType.DYNAMIC_ACCELERATION_STRAIGHT, crit2)

	collector.start_collection(chassis1)
	validator.arm_test(prof2, collector, goal_area)

	var result2_dict := {"res": null}
	validator.test_finished.connect(func(res): result2_dict["res"] = res, CONNECT_ONE_SHOT)

	# Simular 1.1 segundos sin cruzar la meta
	validator._physics_process(1.1)

	assert(result2_dict["res"] != null, "Debe haber emitido test_finished por timeout")
	var r2: HarnessContracts.HarnessResult = result2_dict["res"]
	assert(r2.verdict == HarnessContracts.TestVerdict.TIMEOUT, "Veredicto debe ser TIMEOUT")
	print("   ✅ Caso 2 Veredicto: %s | %s" % [r2.verdict, r2.verdict_summary])

	# ──────────────────────────────────────────────────────────────────────────
	# CASO 3: Test Dinámico con Vuelco Lateral (FAILED)
	# ──────────────────────────────────────────────────────────────────────────
	print("\n--- Caso 3: Test Dinámico con Vuelco ---")
	var crit3 := HarnessContracts.TestCriteria.new()
	crit3.timeout_seconds = 5.0
	crit3.max_allowed_roll_deg = 25.0
	var prof3 := HarnessContracts.TestProfile.create("Auto_Inestable", "user://test3.rsd", HarnessContracts.TestType.DYNAMIC_ACCELERATION_STRAIGHT, crit3)

	collector.start_collection(chassis1)
	chassis1.rotation.z = deg_to_rad(32.0) # Vuelco a 32°
	collector._physics_process(0.016)

	validator.arm_test(prof3, collector, goal_area)

	var result3_dict := {"res": null}
	validator.test_finished.connect(func(res): result3_dict["res"] = res, CONNECT_ONE_SHOT)

	# Evaluar frame
	validator._physics_process(0.016)

	assert(result3_dict["res"] != null, "Debe haber detectado vuelco")
	var r3: HarnessContracts.HarnessResult = result3_dict["res"]
	assert(r3.verdict == HarnessContracts.TestVerdict.FAILED, "Veredicto debe ser FAILED")
	print("   ✅ Caso 3 Veredicto: %s | %s" % [r3.verdict, r3.verdict_summary])

	# ──────────────────────────────────────────────────────────────────────────
	# CASO 4: Test Estático de Banco Dyno de Engranajes (PASSED)
	# ──────────────────────────────────────────────────────────────────────────
	print("\n--- Caso 4: Test Estático Dyno de Engranajes ---")
	var crit4 := HarnessContracts.TestCriteria.new()
	crit4.static_hold_seconds = 2.0
	crit4.min_sustained_torque_nm = 500.0
	crit4.max_allowed_gear_stress = 1.0 # Menor a 1.0 es seguro
	var prof4 := HarnessContracts.TestProfile.create("Dyno_Engranajes", "user://test4.rsd", HarnessContracts.TestType.STATIC_GEAR_STRESS, crit4)

	collector.start_collection(chassis1)
	collector.peak_torque_nm = 1200.0
	collector.peak_gear_stress = 0.65 # 65% de carga

	validator.arm_test(prof4, collector, null) # Sin goal area

	var result4_dict := {"res": null}
	validator.test_finished.connect(func(res): result4_dict["res"] = res, CONNECT_ONE_SHOT)

	# Simular 2.1 segundos bajo carga estática
	validator._physics_process(2.1)

	assert(result4_dict["res"] != null, "Debe haber finalizado el test de dyno")
	var r4: HarnessContracts.HarnessResult = result4_dict["res"]
	assert(r4.verdict == HarnessContracts.TestVerdict.PASSED, "Veredicto debe ser PASSED")
	print("   ✅ Caso 4 Veredicto: %s | %s" % [r4.verdict, r4.verdict_summary])

	print("\n--- Reporte Diagnóstico del Caso 4 (Banco de Engranajes) ---")
	print(r4.format_diagnostic_output())

	print("\n>>> ✅ harness_validator.gd verificado y validado con éxito.")
	quit(0)
