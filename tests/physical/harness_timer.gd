## harness_timer.gd
## Módulo Cronómetro y Benchmarking Modular para el Arnés de Validación Física Empírica.
##
## Mide con precisión de microsegundos (Time.get_ticks_usec) la latencia de cada fase del ciclo de vida
## (carga de blueprint, instanciación física, asentamiento, simulación del test y limpieza),
## permitiendo detectar cuellos de botella en la física de Godot o en el andamiaje del vehículo.

class_name HarnessTimer
extends Node

const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")

signal stage_completed(stage: HarnessContracts.LifecycleStage, duration_ms: float)
signal cycle_completed(blueprint_name: String, breakdown: HarnessContracts.TimingBreakdown)

var active_blueprint_name: String = ""
var cycle_start_usec: int = 0
var stage_start_timestamps: Dictionary = {} # LifecycleStage -> int (usec)
var current_breakdown: HarnessContracts.TimingBreakdown = null

# Historial acumulado de todos los vehículos probados en la sesión
var suite_history: Array[Dictionary] = [] # Array de { "name": String, "breakdown": TimingBreakdown }

func _ready() -> void:
	reset_timer()

func reset_timer() -> void:
	active_blueprint_name = ""
	cycle_start_usec = 0
	stage_start_timestamps.clear()
	current_breakdown = HarnessContracts.TimingBreakdown.new()

## Inicia el cronómetro para un nuevo vehículo en la cola
func start_vehicle_cycle(blueprint_name: String) -> void:
	active_blueprint_name = blueprint_name
	cycle_start_usec = Time.get_ticks_usec()
	stage_start_timestamps.clear()
	current_breakdown = HarnessContracts.TimingBreakdown.new()

## Marca el inicio de una fase específica del ciclo de vida
func mark_stage_start(stage: HarnessContracts.LifecycleStage) -> void:
	stage_start_timestamps[stage] = Time.get_ticks_usec()

## Marca el final de una fase específica y calcula la duración en milisegundos
func mark_stage_end(stage: HarnessContracts.LifecycleStage) -> float:
	var end_usec := Time.get_ticks_usec()
	var start_usec: int = stage_start_timestamps.get(stage, end_usec)
	var delta_usec: int = max(0, end_usec - start_usec)
	var duration_ms: float = float(delta_usec) / 1000.0

	if current_breakdown == null:
		current_breakdown = HarnessContracts.TimingBreakdown.new()

	match stage:
		HarnessContracts.LifecycleStage.BLUEPRINT_LOAD:
			current_breakdown.blueprint_load_ms = duration_ms
		HarnessContracts.LifecycleStage.SPAWN:
			current_breakdown.spawn_ms = duration_ms
		HarnessContracts.LifecycleStage.PHYSICS_SETTLE:
			current_breakdown.physics_settle_ms = duration_ms
		HarnessContracts.LifecycleStage.TEST_RUN:
			current_breakdown.test_run_sec = duration_ms / 1000.0
		HarnessContracts.LifecycleStage.TEARDOWN:
			current_breakdown.teardown_ms = duration_ms

	stage_completed.emit(stage, duration_ms)
	return duration_ms

## Finaliza el ciclo completo del vehículo y calcula el tiempo total
func finish_vehicle_cycle() -> HarnessContracts.TimingBreakdown:
	var end_usec := Time.get_ticks_usec()
	var total_delta_usec: int = max(0, end_usec - cycle_start_usec)
	var total_ms: float = float(total_delta_usec) / 1000.0

	if current_breakdown == null:
		current_breakdown = HarnessContracts.TimingBreakdown.new()

	current_breakdown.total_cycle_ms = total_ms

	suite_history.append({
		"name": active_blueprint_name,
		"breakdown": current_breakdown
	})

	cycle_completed.emit(active_blueprint_name, current_breakdown)
	return current_breakdown

## Retorna el desglose de tiempos del ciclo actual
func get_current_breakdown() -> HarnessContracts.TimingBreakdown:
	if current_breakdown == null:
		current_breakdown = HarnessContracts.TimingBreakdown.new()
	return current_breakdown

## Genera una tabla de benchmarking formateada para consola o reportes
func format_benchmark_table(breakdown: HarnessContracts.TimingBreakdown = null) -> String:
	var bd := breakdown if breakdown != null else current_breakdown
	if bd == null:
		return "Sin datos de cronómetro disponibles."

	var total := maxf(bd.total_cycle_ms, 0.001)
	var test_ms := bd.test_run_sec * 1000.0

	var p_load := (bd.blueprint_load_ms / total) * 100.0
	var p_spawn := (bd.spawn_ms / total) * 100.0
	var p_settle := (bd.physics_settle_ms / total) * 100.0
	var p_test := (test_ms / total) * 100.0
	var p_teardown := (bd.teardown_ms / total) * 100.0

	var lines: PackedStringArray = []
	lines.append("+---------------------------------------+---------------+------------+")
	lines.append("| Fase del Ciclo de Vida                |  Tiempo (ms)  | %% del Total|")
	lines.append("+---------------------------------------+---------------+------------+")
	lines.append("| 1. Carga de Blueprint (.rsd)          | %10.2f ms |   %7.2f %% |" % [bd.blueprint_load_ms, p_load])
	lines.append("| 2. Instanciación y Spawner (RigidBody)| %10.2f ms |   %7.2f %% |" % [bd.spawn_ms, p_spawn])
	lines.append("| 3. Asentamiento Físico Inicial        | %10.2f ms |   %7.2f %% |" % [bd.physics_settle_ms, p_settle])
	lines.append("| 4. Simulación Activa del Ensayo       | %10.2f ms |   %7.2f %% |" % [test_ms, p_test])
	lines.append("| 5. Limpieza y Despawn (Teardown)      | %10.2f ms |   %7.2f %% |" % [bd.teardown_ms, p_teardown])
	lines.append("+---------------------------------------+---------------+------------+")
	lines.append("| TIEMPO TOTAL DEL ENSAYO               | %10.2f ms |   100.00 %% |" % total)
	lines.append("+---------------------------------------+---------------+------------+")
	return "\n".join(lines)

## Genera un resumen agregado de todos los vehículos probados en la sesión
func format_suite_summary() -> String:
	if suite_history.is_empty():
		return "No se han ejecutado ensayos aún."

	var lines: PackedStringArray = []
	lines.append("=== RESUMEN DE BENCHMARKING DE LA SUITE (%d VEHÍCULOS) ===" % suite_history.size())
	lines.append(String("%-30s | %-12s | %-12s | %-12s") % ["Vehículo / Plano", "Spawn (ms)", "Test (s)", "Total (ms)"])
	lines.append("------------------------------------------------------------------------")

	var avg_spawn := 0.0
	var avg_test := 0.0
	var avg_total := 0.0

	for entry in suite_history:
		var bp_name: String = entry.get("name", "N/A")
		var bd: HarnessContracts.TimingBreakdown = entry.get("breakdown")
		lines.append(String("%-30s | %10.2f ms | %10.3f s | %10.2f ms") % [
			bp_name.substr(0, 30),
			bd.spawn_ms,
			bd.test_run_sec,
			bd.total_cycle_ms
		])
		avg_spawn += bd.spawn_ms
		avg_test += bd.test_run_sec
		avg_total += bd.total_cycle_ms

	var n := float(suite_history.size())
	avg_spawn /= n
	avg_test /= n
	avg_total /= n

	lines.append("------------------------------------------------------------------------")
	lines.append(String("%-30s | %10.2f ms | %10.3f s | %10.2f ms") % [
		"PROMEDIOS DE LA BATERÍA",
		avg_spawn,
		avg_test,
		avg_total
	])
	lines.append("========================================================================")
	return "\n".join(lines)
