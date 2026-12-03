## harness_validator.gd
## Módulo Validador de Ensayos para el Arnés de Validación Física Empírica.
##
## Evalúa cuantitativamente el comportamiento físico del vehículo en tiempo real
## distinguiendo entre suites estáticas (estrés de engranajes y dyno sin traslación)
## y suites dinámicas (aceleración rectilínea, meta con Area3D, vuelco y timeout).

class_name HarnessValidator
extends Node

const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")
const HarnessCollectorScript = preload("res://tests/physical/harness_collector.gd")
const GoalArea3DScript = preload("res://tests/physical/goal_area_3d.gd")

signal test_finished(result: HarnessContracts.HarnessResult)

var active_profile: HarnessContracts.TestProfile = null
var active_collector: Node = null # HarnessCollector
var active_goal_area: Area3D = null

var is_evaluating: bool = false
var elapsed_time_sec: float = 0.0
var test_finished_emitted: bool = false

func _ready() -> void:
	reset_validator()

func reset_validator() -> void:
	is_evaluating = false
	elapsed_time_sec = 0.0
	test_finished_emitted = false
	active_profile = null
	active_collector = null
	if active_goal_area != null and active_goal_area.is_connected("goal_entered", _on_goal_entered):
		active_goal_area.disconnect("goal_entered", _on_goal_entered)
	active_goal_area = null

## Prepara y arma la evaluación para un perfil de prueba específico
func arm_test(profile: HarnessContracts.TestProfile, collector: Node, goal_area: Area3D = null) -> void:
	reset_validator()
	active_profile = profile
	active_collector = collector
	active_goal_area = goal_area

	if active_goal_area != null:
		active_goal_area.goal_entered.connect(_on_goal_entered)

	elapsed_time_sec = 0.0
	test_finished_emitted = false
	is_evaluating = true

func _physics_process(delta: float) -> void:
	if not is_evaluating or test_finished_emitted or active_profile == null:
		return

	elapsed_time_sec += delta
	var crit := active_profile.criteria

	# ── 1. EVALUACIÓN DE SUITES ESTÁTICAS (Sin movimiento / Dyno) ─────────────
	if _is_static_test(active_profile.test_type):
		_evaluate_static_tick(crit)
		return

	# ── 2. EVALUACIÓN DE SUITES DINÁMICAS (Con movimiento / Pista) ─────────────
	_evaluate_dynamic_tick(crit)

func _is_static_test(type: HarnessContracts.TestType) -> bool:
	return type == HarnessContracts.TestType.STATIC_GEAR_STRESS or type == HarnessContracts.TestType.STATIC_BALANCE_COG

## Lógica frame a frame para ensayos estáticos (Estrés de Engranajes / Banco)
func _evaluate_static_tick(crit: HarnessContracts.TestCriteria) -> void:
	var metrics: Dictionary = active_collector.call("get_summary_metrics") if active_collector != null else {}
	var peak_stress: float = metrics.get("peak_gear_stress", 0.0)
	var peak_torque: float = metrics.get("peak_torque_nm", 0.0)

	# Verificar si se superó el límite de esfuerzo torsional
	if peak_stress > crit.max_allowed_gear_stress:
		_conclude_test(
			HarnessContracts.TestVerdict.FAILED,
			"Sobreesfuerzo crítico de engranajes en banco dyno",
			"La transmisión superó el límite de fatiga torsional (Índice %.2f > %.2f)" % [peak_stress, crit.max_allowed_gear_stress],
			"El par motor aplicado excedió la capacidad de torsión admisible del tren de engranajes sin rotación suficiente.",
			"Aumentar el módulo del engranaje, repartir la reducción en dos etapas o limitar el par de entrada."
		)
		return

	# Verificar si completó el tiempo de retención bajo carga estática
	if elapsed_time_sec >= crit.static_hold_seconds:
		if crit.min_sustained_torque_nm > 0.0 and peak_torque < crit.min_sustained_torque_nm:
			_conclude_test(
				HarnessContracts.TestVerdict.FAILED,
				"Par motor sostenido insuficiente",
				"El tren motriz entregó %.1f Nm (Mínimo requerido: %.1f Nm)" % [peak_torque, crit.min_sustained_torque_nm],
				"El motor o la transmisión no generaron la potencia mínima bajo carga estática.",
				"Verificar conexiones de ejes o curva de entrega de torque en bajas RPM."
			)
			return

		_conclude_test(
			HarnessContracts.TestVerdict.PASSED,
			"Prueba estática de banco completada exitosamente",
			"Sostuvo %.1f Nm durante %.2fs sin fallos mecánicos" % [peak_torque, elapsed_time_sec],
			"Los engranajes soportaron la carga estática continua con índice de fatiga seguro (%.2f <= %.2f)." % [peak_stress, crit.max_allowed_gear_stress],
			""
		)

## Lógica frame a frame para ensayos dinámicos (Aceleración / Estabilidad)
func _evaluate_dynamic_tick(crit: HarnessContracts.TestCriteria) -> void:
	var metrics: Dictionary = active_collector.call("get_summary_metrics") if active_collector != null else {}
	var current_roll: float = metrics.get("max_roll_deg", 0.0)

	# 1. Detección de vuelco lateral prematuro
	if current_roll > crit.max_allowed_roll_deg:
		_conclude_test(
			HarnessContracts.TestVerdict.FAILED,
			"Vuelco lateral prematuro detectado",
			"El vehículo volcó (Roll de %.1f° superó el límite permitido de %.1f°)" % [current_roll, crit.max_allowed_roll_deg],
			"Transferencia de masa lateral desestabilizó el chasis antes de alcanzar la meta.",
			"Bajar el centro de gravedad (Y < 0.6m), ensanchar la vía delantera o endurecer amortiguadores."
		)
		return

	# 2. Detección de agotamiento de tiempo límite (Timeout)
	if elapsed_time_sec >= crit.timeout_seconds:
		var dist: float = metrics.get("final_distance_m", 0.0)
		var spd: float = metrics.get("final_speed_ms", 0.0)
		var avg_slip: float = metrics.get("avg_wheel_slip", 0.0)
		_conclude_test(
			HarnessContracts.TestVerdict.TIMEOUT,
			"Tiempo límite agotado (Timeout)",
			"No alcanzó la meta en %.2fs (Recorrido alcanzado: %.1fm a %.1fm/s)" % [crit.timeout_seconds, dist, spd],
			"Falta de aceleración o agarre insuficiente (Slip promedio: %.2f) provocó que el vehículo no cubriera el tramo a tiempo." % avg_slip,
			"Revisar relación de transmisión para mayor aceleración o aumentar agarre de neumáticos."
		)

## Callback al ingresar al sensor de meta GoalArea3D
func _on_goal_entered(body: Node3D, data: Dictionary) -> void:
	if not is_evaluating or test_finished_emitted or active_profile == null:
		return

	var crit := active_profile.criteria
	var speed: float = data.get("speed_ms", 0.0)
	var roll: float = data.get("roll_deg", 0.0)
	var metrics: Dictionary = active_collector.call("get_summary_metrics") if active_collector != null else {}
	var dist: float = metrics.get("final_distance_m", 50.0)

	# Validar velocidad mínima
	if crit.min_entry_speed > 0.0 and speed < crit.min_entry_speed:
		_conclude_test(
			HarnessContracts.TestVerdict.FAILED,
			"Velocidad de entrada a meta insuficiente",
			"Cruzó a %.2f m/s (Mínimo requerido: %.2f m/s)" % [speed, crit.min_entry_speed],
			"Aceleración insuficiente a lo largo de los %.1fm de recta." % dist,
			"Acortar la relación de transmisión (mayor reducción) o reducir masa total del chasis."
		)
		return

	# Validar velocidad máxima (comprobación de sanidad física)
	if crit.max_entry_speed > 0.0 and speed > crit.max_entry_speed:
		_conclude_test(
			HarnessContracts.TestVerdict.FAILED,
			"Velocidad de entrada inverosímil o excesiva",
			"Cruzó a %.2f m/s (Máximo físico admisible: %.2f m/s)" % [speed, crit.max_entry_speed],
			"Posible anomalía de integración física o impulso desacoplado.",
			"Verificar constantes de amortiguamiento y fricción de joints."
		)
		return

	# Validar estabilidad al cruce
	if roll > crit.max_allowed_roll_deg:
		_conclude_test(
			HarnessContracts.TestVerdict.FAILED,
			"Inestabilidad al cruzar la meta",
			"Cruzó con inclinación lateral de %.1f° (Límite: %.1f°)" % [roll, crit.max_allowed_roll_deg],
			"Desestabilización en el tramo final.",
			"Ajustar convergencia y auto-centrado de dirección."
		)
		return

	# Éxito completo
	_conclude_test(
		HarnessContracts.TestVerdict.PASSED,
		"Meta alcanzada exitosamente en GoalArea3D",
		"Completó el recorrido de %.1fm en %.2fs con velocidad de entrada de %.2f m/s" % [dist, elapsed_time_sec, speed],
		"El vehículo mantuvo tracción efectiva continua y estabilidad dinámica dentro de los límites estipulados.",
		""
	)

func _conclude_test(verdict: HarnessContracts.TestVerdict, event_desc: String, summary: String, explanation: String, recommendation: String) -> void:
	if test_finished_emitted:
		return

	test_finished_emitted = true
	is_evaluating = false

	var result: HarnessContracts.HarnessResult = null
	if active_collector != null and active_collector.has_method("build_harness_result"):
		result = active_collector.call("build_harness_result", active_profile, verdict, event_desc, summary, explanation, recommendation)
	else:
		result = HarnessContracts.HarnessResult.new()
		result.profile = active_profile
		result.verdict = verdict
		result.event_description = event_desc
		result.verdict_summary = summary
		result.physical_explanation = explanation
		result.physical_recommendation = recommendation

	test_finished.emit(result)

## Aborta el ensayo manualmente por anomalía externa
func abort_test(reason: String) -> void:
	_conclude_test(
		HarnessContracts.TestVerdict.ABORTED,
		"Ensayo abortado manualmente",
		reason,
		"Interrupción forzada por el arnés o el operador.",
		""
	)
