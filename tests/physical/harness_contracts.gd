## harness_contracts.gd
## Especificación de Contratos de Datos y Formato Diagnóstico para el Arnés de Validación Física Empírica.
##
## Define las enumeraciones, clases de datos y el formateador de salida diagnóstica ("Qué pasó y Por qué pasó")
## para comunicar desacopladamente:
##   - El Desencadenador (HarnessDispatcher)
##   - El Recopilador (HarnessCollector)
##   - El Validador (HarnessValidator)
##   - El Cronómetro (HarnessTimer)

class_name HarnessContracts
extends RefCounted

## Tipos de prueba física soportados por el arnés
enum TestType {
	STATIC_GEAR_STRESS,              ## Banco dyno: torsión y resistencia de engranajes a par bloqueado/máximo
	STATIC_BALANCE_COG,              ## Prueba estática de distribución de pesos y centro de gravedad en reposo
	DYNAMIC_ACCELERATION_STRAIGHT,   ## Aceleración rectilínea en pista plana hacia sensor Area3D
	DYNAMIC_TRANSMISSION_COMPARISON, ## Comparativa de aceleración y velocidad punta entre relaciones de marcha
	DYNAMIC_ROLLOVER_STABILITY,      ## Estabilidad dinámica y comprobación de límites de balanceo (roll)
	DYNAMIC_BRAKING                  ## Prueba de desaceleración y distancia de frenado
}

## Veredictos de ejecución de una prueba física
enum TestVerdict {
	PENDING,  ## A la espera de ser procesado por el arnés
	RUNNING,  ## En ejecución activa en la arena física
	PASSED,   ## Cumplió todos los criterios cuantitativos empíricos
	FAILED,   ## Incumplió uno o más criterios físicos (velocidad, vuelco, rotura, bloqueo)
	TIMEOUT,  ## Excedió el tiempo límite estipulado sin alcanzar la meta o condición de cierre
	ABORTED   ## Interrumpido prematuramente (error de instanciación, geometría inválida)
}

## Estados de la máquina de estados del Desencadenador
enum HarnessState {
	IDLE,               ## Sin actividad o en espera de inicio de cola
	LOADING_BLUEPRINT,  ## Leyendo y parseando archivo .rsd
	SPAWNING,           ## Instanciando nodos físicos con VehicleSpawner
	SETTLING_PHYSICS,   ## Asentamiento inicial en el suelo (gravedad y suspensión)
	RUNNING_TEST,       ## Prueba física en progreso activo
	ANALYZING_RESULTS,  ## Evaluando telemetría contra criterios del validador
	TEARDOWN,           ## Limpiando la escena física (despawn de cuerpos rígidos)
	FINISHED,           ## Todos los planos de la cola completados
	ERROR               ## Fallo irrecuperable en el ciclo de vida
}

## Fases del ciclo de vida para el Cronómetro (Benchmarking Modular)
enum LifecycleStage {
	BLUEPRINT_LOAD,  ## Tiempo de lectura del disco y deserialización
	SPAWN,           ## Tiempo de creación e inserción de RigidBody3D / Joints en escena
	PHYSICS_SETTLE,  ## Tiempo para que el vehículo se apoye en el suelo
	TEST_RUN,        ## Duración efectiva de la simulación física
	TEARDOWN,        ## Tiempo de eliminación de memoria y liberación de nodos
	TOTAL            ## Tiempo total de ciclo por vehículo
}

## Criterios de Aceptación Cuantitativos para un Escenario de Prueba
class TestCriteria extends RefCounted:
	var timeout_seconds: float = 6.0
	var min_entry_speed: float = 8.0              ## m/s mínimo al cruzar la meta (si aplica)
	var max_entry_speed: float = 50.0             ## m/s máximo permitido (detección de velocidades absurdas)
	var max_allowed_roll_deg: float = 25.0        ## Límite de balanceo lateral antes de declarar vuelco
	var max_allowed_pitch_deg: float = 40.0       ## Límite de cabeceo longitudinal
	var min_distance_meters: float = 0.0          ## Distancia mínima requerida de recorrido
	var require_goal_area: bool = true            ## Si true, debe ingresar al Area3D objetivo
	var static_hold_seconds: float = 3.0          ## Duración requerida para pruebas estáticas (dyno)
	var min_sustained_torque_nm: float = 0.0      ## Par motor mínimo que debe sostener la transmisión
	var max_allowed_gear_stress: float = 1.0      ## Límite de fatiga torsional antes de rotura (1.0 = nominal máx)
	var max_allowed_gear_slip: float = 0.15       ## Deslizamiento máximo aceptable entre engranajes
	var target_terminal_speed_min: float = 0.0    ## Velocidad terminal mínima en m/s

## Muestra atómica de telemetría recopilada en un frame físico (60 Hz)
class TelemetrySample extends RefCounted:
	var timestamp_sec: float = 0.0
	var position: Vector3 = Vector3.ZERO
	var linear_velocity: Vector3 = Vector3.ZERO
	var speed_ms: float = 0.0
	var acceleration_ms2: float = 0.0
	var roll_deg: float = 0.0
	var pitch_deg: float = 0.0
	var yaw_deg: float = 0.0
	var engine_rpm: float = 0.0
	var applied_torque_nm: float = 0.0
	var effective_gear_ratio: float = 1.0
	var wheel_slip_ratio: float = 0.0
	var gear_stress_ratio: float = 0.0

## Registro de tiempos cronometrados por módulo/etapa
class TimingBreakdown extends RefCounted:
	var blueprint_load_ms: float = 0.0
	var spawn_ms: float = 0.0
	var physics_settle_ms: float = 0.0
	var test_run_sec: float = 0.0
	var teardown_ms: float = 0.0
	var total_cycle_ms: float = 0.0

	func to_summary_string() -> String:
		return "Load: %.2fms | Spawn: %.2fms | Settle: %.2fms | Test: %.3fs | Teardown: %.2fms | Total: %.2fms" % [
			blueprint_load_ms, spawn_ms, physics_settle_ms, test_run_sec, teardown_ms, total_cycle_ms
		]

## Perfil de Prueba que enlaza un plano con su tipo de test y criterios
class TestProfile extends RefCounted:
	var blueprint_path: String = ""
	var blueprint_name: String = ""
	var test_type: TestType = TestType.DYNAMIC_ACCELERATION_STRAIGHT
	var criteria: TestCriteria = TestCriteria.new()
	var description: String = ""

	static func create(p_name: String, p_path: String, type: TestType, p_criteria: TestCriteria = null, desc: String = "") -> TestProfile:
		var prof := TestProfile.new()
		prof.blueprint_name = p_name
		prof.blueprint_path = p_path
		prof.test_type = type
		prof.criteria = p_criteria if p_criteria != null else TestCriteria.new()
		prof.description = desc
		return prof

## Resultado integral y diagnóstico estructurado de un ensayo físico
class HarnessResult extends RefCounted:
	var profile: TestProfile = null
	var verdict: TestVerdict = TestVerdict.PENDING
	var event_description: String = ""
	var verdict_summary: String = ""        ## QUÉ PASÓ
	var physical_explanation: String = ""   ## POR QUÉ PASÓ
	var physical_recommendation: String = ""## Recomendación física (si falló)
	var timings: TimingBreakdown = TimingBreakdown.new()
	
	# Métricas físicas clave alcanzadas
	var final_speed_ms: float = 0.0
	var peak_speed_ms: float = 0.0
	var final_distance_m: float = 0.0
	var max_roll_deg: float = 0.0
	var max_pitch_deg: float = 0.0
	var peak_torque_nm: float = 0.0
	var avg_wheel_slip: float = 0.0
	var peak_gear_stress: float = 0.0
	var gear_ratio_detected: float = 1.0

	## Genera la salida estructurada oficial ("Qué pasó y Por qué pasó")
	func format_diagnostic_output() -> String:
		var out: PackedStringArray = []
		var test_name := _get_test_type_name(profile.test_type if profile != null else TestType.DYNAMIC_ACCELERATION_STRAIGHT)
		var bp_name := profile.blueprint_name if profile != null else "Desconocido"

		out.append("================================================================================")
		if verdict == TestVerdict.PASSED:
			out.append("[TEST-FISICO:EXITO] %s :: '%s'" % [test_name, bp_name])
		elif verdict == TestVerdict.TIMEOUT:
			out.append("[TEST-FISICO:FALLO (TIMEOUT)] %s :: '%s'" % [test_name, bp_name])
		else:
			out.append("[TEST-FISICO:FALLO] %s :: '%s'" % [test_name, bp_name])

		out.append("- Evento: %s" % event_description)
		out.append("- Qué pasó: %s" % verdict_summary)
		out.append("- Telemetría Física:")
		out.append("    • Velocidad final = %.2f m/s (%.1f km/h) | Pico = %.2f m/s" % [final_speed_ms, final_speed_ms * 3.6, peak_speed_ms])
		out.append("    • Recorrido = %.2f metros" % final_distance_m)
		out.append("    • Actitud angular = Roll máx: %.1f° | Pitch máx: %.1f°" % [max_roll_deg, max_pitch_deg])
		out.append("    • Transmisión = Relación: %.2f:1 | Par pico: %.1f Nm | Slip rueda: %.2f" % [gear_ratio_detected, peak_torque_nm, avg_wheel_slip])
		if peak_gear_stress > 0.0:
			out.append("    • Estrés de engranajes = %.2f (Índice de fatiga torsional)" % peak_gear_stress)
		out.append("- Por qué pasó: %s" % physical_explanation)
		
		if not physical_recommendation.is_empty():
			out.append("- Recomendación física: %s" % physical_recommendation)
			
		out.append("- Cronómetro y Benchmarking Modular:")
		out.append("    • %s" % timings.to_summary_string())
		out.append("================================================================================")
		return "\n".join(out)

	static func _get_test_type_name(type: TestType) -> String:
		match type:
			TestType.STATIC_GEAR_STRESS:
				return "Test Estático de Estrés de Engranajes"
			TestType.STATIC_BALANCE_COG:
				return "Test Estático de Centro de Gravedad y Reposo"
			TestType.DYNAMIC_ACCELERATION_STRAIGHT:
				return "Test Dinámico de Aceleración en Recta"
			TestType.DYNAMIC_TRANSMISSION_COMPARISON:
				return "Test Comparativo de Relación de Transmisión"
			TestType.DYNAMIC_ROLLOVER_STABILITY:
				return "Test de Estabilidad Lateral y Anti-Vuelco"
			TestType.DYNAMIC_BRAKING:
				return "Test Dinámico de Deceleración y Frenada"
			_:
				return "Test Físico General"
