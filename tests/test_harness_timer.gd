extends SceneTree

const HarnessTimer = preload("res://tests/physical/harness_timer.gd")
const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")

func _init() -> void:
	print(">>> Verificando módulo Cronómetro y Benchmarking (harness_timer.gd)...")

	var timer := HarnessTimer.new()
	root.add_child(timer)

	# 1. Simular ciclo para Vehículo 1 (Coche Básico 1:1)
	timer.start_vehicle_cycle("01_Recta_Directa_1_1")

	# Fase 1: Carga
	timer.mark_stage_start(HarnessContracts.LifecycleStage.BLUEPRINT_LOAD)
	OS.delay_msec(5)
	var load_ms = timer.mark_stage_end(HarnessContracts.LifecycleStage.BLUEPRINT_LOAD)
	assert(load_ms >= 4.0, "Carga debe registrar al menos ~5ms")

	# Fase 2: Spawn
	timer.mark_stage_start(HarnessContracts.LifecycleStage.SPAWN)
	OS.delay_msec(10)
	var spawn_ms = timer.mark_stage_end(HarnessContracts.LifecycleStage.SPAWN)
	assert(spawn_ms >= 8.0, "Spawn debe registrar al menos ~10ms")

	# Fase 3: Asentamiento
	timer.mark_stage_start(HarnessContracts.LifecycleStage.PHYSICS_SETTLE)
	OS.delay_msec(15)
	var settle_ms = timer.mark_stage_end(HarnessContracts.LifecycleStage.PHYSICS_SETTLE)
	assert(settle_ms >= 12.0, "Asentamiento debe registrar al menos ~15ms")

	# Fase 4: Simulación de Test
	timer.mark_stage_start(HarnessContracts.LifecycleStage.TEST_RUN)
	OS.delay_msec(50)
	var test_ms = timer.mark_stage_end(HarnessContracts.LifecycleStage.TEST_RUN)
	assert(test_ms >= 40.0, "Test debe registrar al menos ~50ms")

	# Fase 5: Limpieza
	timer.mark_stage_start(HarnessContracts.LifecycleStage.TEARDOWN)
	OS.delay_msec(3)
	var teardown_ms = timer.mark_stage_end(HarnessContracts.LifecycleStage.TEARDOWN)
	assert(teardown_ms >= 2.0, "Teardown debe registrar al menos ~3ms")

	# Finalizar ciclo 1
	var breakdown1 = timer.finish_vehicle_cycle()
	assert(breakdown1.total_cycle_ms >= 70.0, "Tiempo total debe ser suma de fases")
	print("\n--- Tabla de Benchmarking (Vehículo 1) ---")
	print(timer.format_benchmark_table())

	# 2. Simular ciclo para Vehículo 2 (Kart Reducción 3:1)
	timer.start_vehicle_cycle("02_Torque_Reduccion_3_1")
	timer.mark_stage_start(HarnessContracts.LifecycleStage.BLUEPRINT_LOAD)
	OS.delay_msec(4)
	timer.mark_stage_end(HarnessContracts.LifecycleStage.BLUEPRINT_LOAD)

	timer.mark_stage_start(HarnessContracts.LifecycleStage.SPAWN)
	OS.delay_msec(12)
	timer.mark_stage_end(HarnessContracts.LifecycleStage.SPAWN)

	timer.mark_stage_start(HarnessContracts.LifecycleStage.PHYSICS_SETTLE)
	OS.delay_msec(15)
	timer.mark_stage_end(HarnessContracts.LifecycleStage.PHYSICS_SETTLE)

	timer.mark_stage_start(HarnessContracts.LifecycleStage.TEST_RUN)
	OS.delay_msec(60)
	timer.mark_stage_end(HarnessContracts.LifecycleStage.TEST_RUN)

	timer.mark_stage_start(HarnessContracts.LifecycleStage.TEARDOWN)
	OS.delay_msec(2)
	timer.mark_stage_end(HarnessContracts.LifecycleStage.TEARDOWN)

	var breakdown2 = timer.finish_vehicle_cycle()

	# 3. Comprobar resumen de batería multivehículo
	print("\n--- Resumen de Batería de Ensayos ---")
	var suite_summary = timer.format_suite_summary()
	print(suite_summary)
	assert(timer.suite_history.size() == 2, "Debe haber 2 vehículos en el historial")

	print("\n>>> ✅ harness_timer.gd verificado y validado con éxito.")
	quit(0)
