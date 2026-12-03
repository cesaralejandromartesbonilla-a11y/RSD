## harness_dispatcher.gd
## Módulo Desencadenador y Gestor de Cola Secuencial para el Arnés de Validación Física Empírica.
##
## Orquesta la ejecución ordenada de una batería de pruebas sobre planos (.rsd):
##   1. Carga el plano con BlueprintManager.
##   2. Genera el vehículo físico articulado con VehicleSpawner en la arena.
##   3. Concede el tiempo de asentamiento de física (gravedad y suspensión).
##   4. Activa la recopilación de telemetría y supervisión de validación.
##   5. Aplica aceleración continua para el ensayo dinámico o prueba de dyno.
##   6. Espera a que termine la prueba (meta alcanzada, vuelco, rotura o timeout).
##   7. Limpia y libera el vehículo (despawn) antes de pasar al siguiente plano.

class_name HarnessDispatcher
extends Node

const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")
const BlueprintManagerScript = preload("res://core/blueprint_manager.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")
const HarnessTimerScript = preload("res://tests/physical/harness_timer.gd")
const HarnessCollectorScript = preload("res://tests/physical/harness_collector.gd")
const HarnessValidatorScript = preload("res://tests/physical/harness_validator.gd")
const PhysicalHarnessArenaScript = preload("res://tests/physical/physical_harness_arena.gd")

signal queue_started(total_tests: int)
signal test_started(profile: HarnessContracts.TestProfile, index: int, total: int)
signal test_completed(result: HarnessContracts.HarnessResult)
signal all_tests_completed(results: Array)
signal state_changed(old_state: HarnessContracts.HarnessState, new_state: HarnessContracts.HarnessState)

@export var settle_time_sec: float = 0.25 ## Tiempo de espera para que la suspensión se asiente antes de acelerar
@export var auto_throttle: bool = true   ## Si true, aplica acelerador automático durante el ensayo
@export var inter_test_delay_sec: float = 0.6 ## Pausa entre pruebas para observar el resultado final antes de la transición

var arena: Node3D = null          # PhysicalHarnessArena
var spawner: Node3D = null        # VehicleSpawner
var timer: Node = null            # HarnessTimer
var collector: Node = null        # HarnessCollector
var validator: Node = null        # HarnessValidator

var queue: Array[HarnessContracts.TestProfile] = []
var results: Array[HarnessContracts.HarnessResult] = []
var current_index: int = -1
var current_state: HarnessContracts.HarnessState = HarnessContracts.HarnessState.IDLE

var _settle_timer: float = 0.0
var _transition_timer: float = 0.0
var _pending_result: HarnessContracts.HarnessResult = null

func _ready() -> void:
	_ensure_components()

func _ensure_components() -> void:
	if timer == null:
		timer = get_node_or_null("HarnessTimer")
		if timer == null:
			timer = HarnessTimerScript.new()
			timer.name = "HarnessTimer"
			add_child(timer)

	if collector == null:
		collector = get_node_or_null("HarnessCollector")
		if collector == null:
			collector = HarnessCollectorScript.new()
			collector.name = "HarnessCollector"
			add_child(collector)

	if validator == null:
		validator = get_node_or_null("HarnessValidator")
		if validator == null:
			validator = HarnessValidatorScript.new()
			validator.name = "HarnessValidator"
			add_child(validator)

		if not validator.is_connected("test_finished", _on_test_finished):
			validator.connect("test_finished", _on_test_finished)

## Configura los nodos de escena necesarios para el arnés
func setup(p_arena: Node3D, p_spawner: Node3D) -> void:
	arena = p_arena
	spawner = p_spawner
	_ensure_components()

## Agrega un perfil de prueba a la cola
func add_profile(profile: HarnessContracts.TestProfile) -> void:
	queue.append(profile)

## Agrega un plano a la cola con parámetros simplificados
func add_blueprint(
	blueprint_name: String,
	blueprint_path: String,
	test_type: HarnessContracts.TestType,
	criteria: HarnessContracts.TestCriteria = null,
	description: String = ""
) -> void:
	var prof := HarnessContracts.TestProfile.create(blueprint_name, blueprint_path, test_type, criteria, description)
	queue.append(prof)

## Limpia la cola y los resultados
func clear_queue() -> void:
	queue.clear()
	results.clear()
	current_index = -1
	_set_state(HarnessContracts.HarnessState.IDLE)

## Inicia la ejecución secuencial de la cola
func start_queue() -> void:
	if queue.is_empty():
		push_warning("[HarnessDispatcher] La cola de pruebas está vacía.")
		return

	results.clear()
	current_index = 0
	queue_started.emit(queue.size())
	print("\n================================================================================")
	print("[HARNESS-DISPATCHER] Iniciando ejecución secuencial de %d pruebas físicas" % queue.size())
	print("================================================================================")
	_start_current_test()

func _start_current_test() -> void:
	if current_index < 0 or current_index >= queue.size():
		_finish_all_tests()
		return

	var profile: HarnessContracts.TestProfile = queue[current_index]
	test_started.emit(profile, current_index, queue.size())
	var loc_str := "BANCO DYNO ESTÁTICO (X = 14m, Z = 0m)" if (profile.test_type == HarnessContracts.TestType.STATIC_GEAR_STRESS or profile.test_type == HarnessContracts.TestType.STATIC_BALANCE_COG) else "PISTA DINÁMICA RECTA (X = 0m, Z = 0m)"
	print("\n>>> [%d/%d] Preparando prueba: '%s' | Ubicación: [%s]\n    Detalle: %s" % [
		current_index + 1, queue.size(), profile.blueprint_name, loc_str, profile.description
	])

	# ── 1. CARGA DE BLUEPRINT (.rsd) ──────────────────────────────────────────
	_set_state(HarnessContracts.HarnessState.LOADING_BLUEPRINT)
	timer.call("start_vehicle_cycle", profile.blueprint_name)
	timer.call("mark_stage_start", HarnessContracts.LifecycleStage.BLUEPRINT_LOAD)

	var graph: Node = VehicleGraphScript.new()
	var load_ok: bool = false

	if profile.blueprint_path.is_empty():
		# Si no hay ruta, intentar cargar por nombre
		load_ok = bool(BlueprintManagerScript.load_blueprint(profile.blueprint_name, graph))
	else:
		load_ok = bool(BlueprintManagerScript.load_blueprint(profile.blueprint_path, graph))

	timer.call("mark_stage_end", HarnessContracts.LifecycleStage.BLUEPRINT_LOAD)

	if not load_ok or graph.call("part_count") == 0:
		printerr("[HarnessDispatcher] Error al cargar plano '%s' en ruta '%s'" % [profile.blueprint_name, profile.blueprint_path])
		_abort_current_test("Error de carga de blueprint: archivo no encontrado o grafo vacío.")
		return

	# ── 2. INSTANCIACIÓN FÍSICA (SPAWNER) ──────────────────────────────────────
	_set_state(HarnessContracts.HarnessState.SPAWNING)
	timer.call("mark_stage_start", HarnessContracts.LifecycleStage.SPAWN)

	if spawner == null:
		printerr("[HarnessDispatcher] Falta referencia a VehicleSpawner.")
		_abort_current_test("VehicleSpawner no configurado en el arnés.")
		return

	var spawn_xform := Transform3D.IDENTITY
	if arena != null and arena.has_method("get_spawn_transform"):
		spawn_xform = arena.call("get_spawn_transform", profile.test_type)

	var spawn_ok: bool = bool(spawner.call("spawn_from_graph", graph, spawn_xform.origin))
	timer.call("mark_stage_end", HarnessContracts.LifecycleStage.SPAWN)

	if not spawn_ok or spawner.get("chassis") == null:
		printerr("[HarnessDispatcher] Error al instanciar vehículo desde el grafo.")
		_abort_current_test("VehicleSpawner falló al generar el cuerpo rígido del chasis.")
		return

	var chassis: RigidBody3D = spawner.get("chassis")
	var drive_ctrl: Node = spawner.get("drive_controller")

	# Si es ensayo estático (Dyno), fijar en el banco
	if profile.test_type == HarnessContracts.TestType.STATIC_GEAR_STRESS or profile.test_type == HarnessContracts.TestType.STATIC_BALANCE_COG:
		if arena != null and arena.get("dyno_station") != null:
			var dyno: Node = arena.get("dyno_station")
			dyno.call("clamp_vehicle", chassis)
	else:
		# Si es ensayo dinámico, armar el sensor de meta
		if arena != null and arena.has_method("arm_goal_for_vehicle"):
			arena.call("arm_goal_for_vehicle", chassis)

	# ── 3. ASENTAMIENTO FÍSICO INICIAL ─────────────────────────────────────────
	_set_state(HarnessContracts.HarnessState.SETTLING_PHYSICS)
	timer.call("mark_stage_start", HarnessContracts.LifecycleStage.PHYSICS_SETTLE)
	_settle_timer = settle_time_sec

func _physics_process(delta: float) -> void:
	if current_state == HarnessContracts.HarnessState.SETTLING_PHYSICS:
		_settle_timer -= delta
		if _settle_timer <= 0.0:
			_settle_physics_and_start_run()
	elif current_state == HarnessContracts.HarnessState.TEARDOWN:
		_transition_timer -= delta
		if _transition_timer <= 0.0:
			_finish_teardown_and_advance()

func _settle_physics_and_start_run() -> void:
	timer.call("mark_stage_end", HarnessContracts.LifecycleStage.PHYSICS_SETTLE)

	# ── 4. INICIO DE LA SIMULACIÓN ACTIVA DEL TEST ─────────────────────────────
	_set_state(HarnessContracts.HarnessState.RUNNING_TEST)
	timer.call("mark_stage_start", HarnessContracts.LifecycleStage.TEST_RUN)

	var profile: HarnessContracts.TestProfile = queue[current_index]
	var chassis: RigidBody3D = spawner.get("chassis")
	var drive_ctrl: Node = spawner.get("drive_controller")
	var goal_area: Area3D = arena.get("goal_area") if arena != null else null

	collector.call("start_collection", chassis, drive_ctrl)
	validator.call("arm_test", profile, collector, goal_area)

	# Aplicar aceleración automática si está configurada
	if auto_throttle:
		Input.action_press("ui_up")

func _on_test_finished(result: HarnessContracts.HarnessResult) -> void:
	if current_state != HarnessContracts.HarnessState.RUNNING_TEST:
		return

	# Liberar acelerador
	if auto_throttle:
		Input.action_release("ui_up")

	# Detener cronómetro de prueba y recopilación
	timer.call("mark_stage_end", HarnessContracts.LifecycleStage.TEST_RUN)
	collector.call("stop_collection")

	# Imprimir diagnóstico estructurado oficial
	print(result.format_diagnostic_output())

	# ── 5. LIMPIEZA Y DESPAWN (TEARDOWN) CON TRANSICIÓN ───────────────────────
	_set_state(HarnessContracts.HarnessState.TEARDOWN)
	timer.call("mark_stage_start", HarnessContracts.LifecycleStage.TEARDOWN)
	_pending_result = result
	_transition_timer = inter_test_delay_sec

func _finish_teardown_and_advance() -> void:
	if arena != null and arena.has_method("reset_arena"):
		arena.call("reset_arena")

	if spawner != null and spawner.has_method("despawn"):
		spawner.call("despawn")

	timer.call("mark_stage_end", HarnessContracts.LifecycleStage.TEARDOWN)
	var breakdown = timer.call("finish_vehicle_cycle")
	if _pending_result != null:
		_pending_result.timings = breakdown
		results.append(_pending_result)
		test_completed.emit(_pending_result)
		_pending_result = null

	# Avanzar secuencialmente al siguiente vehículo
	current_index += 1
	_start_current_test()

func _abort_current_test(reason: String) -> void:
	if auto_throttle:
		Input.action_release("ui_up")

	var profile: HarnessContracts.TestProfile = queue[current_index]
	var res := HarnessContracts.HarnessResult.new()
	res.profile = profile
	res.verdict = HarnessContracts.TestVerdict.ABORTED
	res.event_description = "Ensayo abortado prematuramente"
	res.verdict_summary = reason
	res.physical_explanation = "El arnés no pudo completar la preparación física del sujeto."
	results.append(res)
	test_completed.emit(res)

	if spawner != null and spawner.has_method("despawn"):
		spawner.call("despawn")
	if arena != null and arena.has_method("reset_arena"):
		arena.call("reset_arena")

	current_index += 1
	_start_current_test()

func _finish_all_tests() -> void:
	_set_state(HarnessContracts.HarnessState.FINISHED)
	if auto_throttle:
		Input.action_release("ui_up")

	print("\n================================================================================")
	print("[HARNESS-DISPATCHER] ✅ Batería de pruebas completada (%d ensayos ejecutados)" % results.size())
	print("================================================================================")

	if timer != null and timer.has_method("format_suite_summary"):
		print("\n" + str(timer.call("format_suite_summary")))

	all_tests_completed.emit(results)

func _set_state(new_state: HarnessContracts.HarnessState) -> void:
	var old_state := current_state
	current_state = new_state
	if old_state != new_state:
		state_changed.emit(old_state, new_state)
