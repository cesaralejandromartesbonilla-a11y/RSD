extends SceneTree

const HarnessCollector = preload("res://tests/physical/harness_collector.gd")
const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")

# Mock simple de DriveController para telemetría
class MockDriveController extends Node:
	var current_rpm: float = 2400.0
	var current_torque: float = 1750.0
	var max_wheel_torque: float = 2500.0
	var wheel_bodies: Array = []
	var powertrain_result = null

func _init() -> void:
	print(">>> Verificando módulo Recopilador de Telemetría (harness_collector.gd)...")

	var collector := HarnessCollector.new()
	root.add_child(collector)

	# 1. Crear sujeto de prueba (RigidBody3D)
	var chassis := RigidBody3D.new()
	chassis.name = "Chassis_Test"
	chassis.position = Vector3(0, 0.4, 0)
	root.add_child(chassis)

	var mock_ctrl := MockDriveController.new()
	root.add_child(mock_ctrl)

	# 2. Iniciar recopilación
	collector.start_collection(chassis, mock_ctrl)
	assert(collector.is_collecting, "El recopilador debe estar activo")

	# Conectar señales para verificar alertas
	var warning_state := {"received": false}
	collector.rollover_warning.connect(func(roll): warning_state["received"] = true)

	# 3. Simular movimiento acelerado durante 10 frames de física
	var delta := 1.0 / 60.0
	for i in range(1, 11):
		# Desplazar y acelerar
		chassis.position.z -= float(i) * 0.5
		chassis.linear_velocity = Vector3(0, 0, -float(i) * 1.5)
		if i == 8:
			# Forzar roll mayor a 25° para disparar advertencia
			chassis.rotation.z = deg_to_rad(28.0)
		collector._physics_process(delta)

	# 4. Detener y evaluar métricas
	var metrics = collector.stop_collection()
	assert(not collector.is_collecting, "El recopilador debe estar detenido")
	assert(metrics["sample_count"] == 10, "Debe haber recopilado 10 muestras")
	assert(metrics["final_distance_m"] > 20.0, "Distancia debe ser > 20m")
	assert(metrics["peak_speed_ms"] >= 15.0, "Velocidad pico debe ser >= 15 m/s")
	assert(metrics["max_roll_deg"] >= 28.0, "Roll máximo debe ser >= 28°")
	assert(warning_state["received"], "Señal de advertencia de vuelco debe haberse emitido")
	print("   ✅ Métricas dinámicas calculadas: Distancia=%.1fm, VelPico=%.1fm/s, RollMáx=%.1f°" % [
		metrics["final_distance_m"], metrics["peak_speed_ms"], metrics["max_roll_deg"]
	])

	# 5. Generar reporte estructurado HarnessResult
	var criteria = HarnessContracts.TestCriteria.new()
	criteria.timeout_seconds = 4.0
	criteria.min_entry_speed = 10.0
	var profile = HarnessContracts.TestProfile.create(
		"Vehiculo_Prueba_Recopilador",
		"res://blueprints/test.rsd",
		HarnessContracts.TestType.DYNAMIC_ACCELERATION_STRAIGHT,
		criteria
	)

	var timings = HarnessContracts.TimingBreakdown.new()
	timings.blueprint_load_ms = 2.1
	timings.spawn_ms = 8.5
	timings.physics_settle_ms = 150.0
	timings.test_run_sec = 0.166
	timings.teardown_ms = 1.0
	timings.total_cycle_ms = 327.6

	var result = collector.build_harness_result(
		profile,
		HarnessContracts.TestVerdict.PASSED,
		"Vehículo completó el tramo dinámico de prueba",
		"Alcanzó 15.0 m/s en 0.17s de simulación",
		"Transmisión entregó 1750 Nm continuos con adherencia estable",
		"",
		timings
	)

	print("\n--- Reporte Diagnóstico Generado por HarnessCollector ---")
	print(result.format_diagnostic_output())

	print("\n>>> ✅ harness_collector.gd verificado y validado con éxito.")
	quit(0)
