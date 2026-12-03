extends SceneTree

const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")

func _init() -> void:
	print(">>> Verificando sintaxis y contratos de tests/physical/harness_contracts.gd...")

	# Probar instanciación de clases de datos
	var criteria = HarnessContracts.TestCriteria.new()
	criteria.timeout_seconds = 5.0
	criteria.min_entry_speed = 10.0
	criteria.max_allowed_roll_deg = 20.0

	var sample = HarnessContracts.TelemetrySample.new()
	sample.speed_ms = 12.5
	sample.roll_deg = 2.1
	sample.applied_torque_nm = 1800.0

	var timings = HarnessContracts.TimingBreakdown.new()
	timings.blueprint_load_ms = 1.2
	timings.spawn_ms = 4.5
	timings.physics_settle_ms = 200.0
	timings.test_run_sec = 3.42
	timings.teardown_ms = 0.8
	timings.total_cycle_ms = 3626.5

	var profile = HarnessContracts.TestProfile.create(
		"Test Coche Directo",
		"user://blueprints/01_Coche_Basico.rsd",
		HarnessContracts.TestType.DYNAMIC_ACCELERATION_STRAIGHT,
		criteria,
		"Prueba de aceleración directa 1:1"
	)

	var result = HarnessContracts.HarnessResult.new()
	result.profile = profile
	result.verdict = HarnessContracts.TestVerdict.PASSED
	result.event_description = "Sujeto 'Chassis' ingresó a GoalArea3D"
	result.verdict_summary = "Completó el recorrido de 50m en 3.42s"
	result.physical_explanation = "Las 4 ruedas mantuvieron agarre óptimo (slip < 0.12) con tracción constante."
	result.timings = timings
	result.final_speed_ms = 14.2
	result.peak_speed_ms = 14.8
	result.final_distance_m = 50.3
	result.max_roll_deg = 1.8
	result.max_pitch_deg = 0.5
	result.peak_torque_nm = 1800.0
	result.avg_wheel_slip = 0.08
	result.gear_ratio_detected = 1.0

	var output = result.format_diagnostic_output()
	print(output)
	print("\n>>> ✅ harness_contracts.gd verificado y validado con éxito.")
	quit(0)
