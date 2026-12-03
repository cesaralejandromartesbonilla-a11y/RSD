## harness_runner.gd
## Ejecutor Principal y Orquestador de la Batería Completa del Arnés de Validación Física.
##
## Corre la escena completa con el bucle de física de Godot activo a 60 Hz (gravedad,
## fricción, suspensión y articulaciones mecánicas reales), procesando la suite oficial
## de planos secuencialmente de principio a fin.

class_name HarnessRunner
extends Node3D

const HarnessSuiteRegistryScript = preload("res://tests/physical/harness_suite_registry.gd")
const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")

@export var auto_start: bool = true
@export var auto_quit_on_finish: bool = true
@export var max_suite_duration_sec: float = 45.0

var arena: Node3D = null
var spawner: Node3D = null
var dispatcher: Node = null

var _elapsed_suite_time: float = 0.0
var _is_running: bool = false

func _ready() -> void:
	arena = get_node_or_null("PhysicalHarnessArena")
	spawner = get_node_or_null("VehicleSpawner")
	dispatcher = get_node_or_null("HarnessDispatcher")

	if arena == null or spawner == null or dispatcher == null:
		printerr("[HarnessRunner] Error: Faltan nodos hijos requeridos en la escena.")
		if auto_quit_on_finish:
			get_tree().quit(1)
		return

	dispatcher.call("setup", arena, spawner)
	dispatcher.connect("all_tests_completed", _on_all_tests_completed)

	if auto_start:
		start_full_suite()

func start_full_suite() -> void:
	print("\n################################################################################")
	print("### INICIANDO EJECUCIÓN COMPLETA DEL ARNÉS DE VALIDACIÓN FÍSICA EMPÍRICA     ###")
	print("################################################################################")

	HarnessSuiteRegistryScript.populate_dispatcher(dispatcher)
	_is_running = true
	_elapsed_suite_time = 0.0
	dispatcher.call("start_queue")

func _process(delta: float) -> void:
	if not _is_running:
		return

	_elapsed_suite_time += delta
	if _elapsed_suite_time >= max_suite_duration_sec:
		_is_running = false
		printerr("\n[HarnessRunner] ⚠️ Tiempo máximo de seguridad de la suite excedido (%.1fs). Abortando." % max_suite_duration_sec)
		if auto_quit_on_finish:
			get_tree().quit(1)

func _on_all_tests_completed(results: Array) -> void:
	_is_running = false
	print("\n################################################################################")
	print("### RESUMEN CONSOLIDADO FINAL DE LA SUITE (%d ENSAYOS FÍSICOS)               ###" % results.size())
	print("################################################################################\n")

	var passed_count := 0
	var failed_count := 0
	var timeout_count := 0

	print(String("%-4s | %-28s | %-10s | %-12s | %-10s") % ["#", "Plano / Vehículo", "Veredicto", "Velocidad", "Tiempo Test"])
	print("--------------------------------------------------------------------------------")

	var idx := 1
	for r: HarnessContracts.HarnessResult in results:
		var verdict_str := ""
		match r.verdict:
			HarnessContracts.TestVerdict.PASSED:
				verdict_str = "EXITO"
				passed_count += 1
			HarnessContracts.TestVerdict.TIMEOUT:
				verdict_str = "TIMEOUT"
				timeout_count += 1
			_:
				verdict_str = "FALLO"
				failed_count += 1

		var bp_name := r.profile.blueprint_name if r.profile != null else "Desconocido"
		var speed_str := "%.1f m/s" % r.peak_speed_ms
		var time_str := "%.2f s" % r.timings.test_run_sec

		print(String("%-4d | %-28s | %-10s | %-12s | %-10s") % [
			idx, bp_name.substr(0, 28), verdict_str, speed_str, time_str
		])
		idx += 1

	print("--------------------------------------------------------------------------------")
	print("BALANCE FINAL: %d Exitosos | %d Fallidos | %d Timeouts (Total: %d)" % [
		passed_count, failed_count, timeout_count, results.size()
	])
	print("################################################################################\n")

	if auto_quit_on_finish:
		# Salir con 0 si todos los tests concluyeron su ciclo ordenadamente
		get_tree().quit(0)
