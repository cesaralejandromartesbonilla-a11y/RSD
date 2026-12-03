extends SceneTree

const HarnessDispatcher = preload("res://tests/physical/harness_dispatcher.gd")
const PhysicalHarnessArena = preload("res://tests/physical/physical_harness_arena.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")
const BlueprintManagerScript = preload("res://core/blueprint_manager.gd")
const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")

func _init() -> void:
	print(">>> Verificando módulo Desencadenador y Gestor de Cola (harness_dispatcher.gd)...")

	# Asegurar que existan los presets de prueba en user://blueprints
	BlueprintManagerScript.ensure_dir()

	# 1. Instanciar Arena y Spawner
	var arena_scene = load("res://tests/physical/physical_harness_arena.tscn") as PackedScene
	var arena: Node3D = arena_scene.instantiate()
	root.add_child(arena)

	var spawner: VehicleSpawner = VehicleSpawnerScript.new()
	spawner.name = "VehicleSpawner"
	root.add_child(spawner)

	# 2. Instanciar Desencadenador
	var dispatcher := HarnessDispatcher.new()
	dispatcher.name = "HarnessDispatcher"
	dispatcher.settle_time_sec = 0.05 # Rápido para test
	dispatcher.auto_throttle = true
	root.add_child(dispatcher)

	dispatcher.setup(arena, spawner)

	# 3. Configurar cola con 2 planos distintos
	var crit1 := HarnessContracts.TestCriteria.new()
	crit1.timeout_seconds = 2.0
	crit1.min_entry_speed = 5.0

	var crit2 := HarnessContracts.TestCriteria.new()
	crit2.timeout_seconds = 2.0
	crit2.static_hold_seconds = 0.5
	crit2.min_sustained_torque_nm = 100.0

	# Test 1: Coche Básico (Dinámico)
	dispatcher.add_blueprint(
		"01_Coche_Basico",
		"user://blueprints/01_Coche_Basico.rsd",
		HarnessContracts.TestType.DYNAMIC_ACCELERATION_STRAIGHT,
		crit1,
		"Test dinámico de aceleración rectilínea"
	)

	# Test 2: Kart Reducción 3:1 (Estático / Dyno)
	dispatcher.add_blueprint(
		"02_Kart_Reduccion_3_1",
		"user://blueprints/02_Kart_Reduccion_3_1.rsd",
		HarnessContracts.TestType.STATIC_GEAR_STRESS,
		crit2,
		"Test estático de banco dyno bajo carga"
	)

	var queue_done := {"finished": false, "results": []}
	dispatcher.all_tests_completed.connect(func(res_list):
		queue_done["finished"] = true
		queue_done["results"] = res_list
	)

	# 4. Iniciar ejecución secuencial
	dispatcher.start_queue()

	# 5. Ejecutar bucle físico de simulación hasta que termine toda la cola
	var max_ticks := 300 # ~5 segundos a 60 Hz
	var tick := 0
	while not queue_done["finished"] and tick < max_ticks:
		# Avanzar físicas
		dispatcher._physics_process(1.0 / 60.0)
		if dispatcher.validator != null and dispatcher.validator.has_method("_physics_process"):
			dispatcher.validator._physics_process(1.0 / 60.0)
		if dispatcher.collector != null and dispatcher.collector.has_method("_physics_process"):
			dispatcher.collector._physics_process(1.0 / 60.0)
		tick += 1

	assert(queue_done["finished"], "La cola de pruebas debió haber finalizado dentro del límite de ticks")
	assert(queue_done["results"].size() == 2, "Deben haberse registrado 2 resultados de prueba")

	var r1: HarnessContracts.HarnessResult = queue_done["results"][0]
	var r2: HarnessContracts.HarnessResult = queue_done["results"][1]

	print("\n--- Verificación de Resultados Secuenciales ---")
	print("• Test 1 ('%s'): Veredicto = %s | %s" % [r1.profile.blueprint_name, r1.verdict, r1.verdict_summary])
	print("• Test 2 ('%s'): Veredicto = %s | %s" % [r2.profile.blueprint_name, r2.verdict, r2.verdict_summary])

	assert(r1.profile.blueprint_name == "01_Coche_Basico", "Test 1 debe corresponder al primer plano")
	assert(r2.profile.blueprint_name == "02_Kart_Reduccion_3_1", "Test 2 debe corresponder al segundo plano")

	# Comprobar que tras la finalización la escena quedó limpia (despawn completado)
	assert(spawner.chassis == null, "El chasis debe haberse liberado tras el último despawn")
	print("   ✅ Escena limpia y memoria liberada: spawner.chassis == null")

	print("\n>>> ✅ harness_dispatcher.gd verificado y validado con éxito.")
	quit(0)
