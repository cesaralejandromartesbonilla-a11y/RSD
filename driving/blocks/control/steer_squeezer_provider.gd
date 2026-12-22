## steer_squeezer_provider.gd — T4 / PartType 393 (PART_STEER_SQUEEZER)
##
## Modela el SteeringInputSqueezer de Trailmakers: reduce el ángulo máximo de
## dirección a alta velocidad para estabilizar el vehículo.
##
## IMPORTANTE — alcance actual (documentado a propósito):
##   Este provider NO aplica fuerza ni par. El contrato de ForceProvider no
##   permite alterar la dirección: `DriveController.apply_steering()` y
##   `ArcadeDriveBackend.apply_steering()` están congelados en esta ola, y
##   `force_provider.gd` no expone ningún canal de escritura hacia el steering.
##   Por tanto el cálculo se implementa aquí y se publica por telemetría; la
##   integración con el backend queda PENDIENTE.
##
## Mapeo de propiedades (NO se reescala force_output):
##   • curve_speed (22.0) → velocidad [m/s] a la que empieza a recortarse.
##   • force_output (0.55) → factor mínimo de ángulo alcanzable.
##
## Ley del recorte (continua y monótona):
##     v <= start          → 1.0
##     v >  start          → 1 - (1-min)·(1 - start/v)
##   v → ∞               → min
## Ejemplos con los valores por defecto: 20 m/s → 1.000; 22 m/s → 1.000;
## 30 m/s → 0.850; 44 m/s → 0.775.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")

## Identidad declarada de la pieza. `build_for()` siempre asigna `part_type`
## antes de llamar a `setup()`; si aquí llega 0 el provider se instanció por una
## ruta que se saltó el registro, y sus propiedades serían las de `get_props(0)`
## (todas a cero): un bloque inerte que parece funcionar. Se falla explícito.
const EXPECTED_PART_TYPE: int = 393

var _start_speed: float = 22.0
var _min_scale: float = 0.55
var _last_speed: float = 0.0
var _steer_scale: float = 1.0
var _configured: bool = false

func get_provider_id() -> String:
	return "steer_squeezer"

func setup(_ctx: Dictionary) -> void:
	if part_type != EXPECTED_PART_TYPE:
		push_error(("SteerSqueezer: part_type=%d (esperado %d). El provider se "
			+ "instanció fuera de BlockRegistry; queda inerte.") % [part_type, EXPECTED_PART_TYPE])
		_configured = false
		return
	var props = PartData.get_props(part_type)
	_start_speed = maxf(props.curve_speed, 0.001)
	_min_scale = clampf(props.force_output, 0.0, 1.0)
	_configured = true

func apply(_delta: float, state: Dictionary) -> void:
	# Bloque de asistencia: no ejerce fuerzas sobre el chasis.
	if not _configured:
		return
	_last_speed = absf(float(state.get("speed_abs", state.get("speed", 0.0))))
	_steer_scale = get_steer_scale(_last_speed)

## Factor multiplicativo del ángulo máximo de dirección a la velocidad dada.
## 1.0 a baja velocidad; decae hacia `force_output` al pasar `curve_speed`.
func get_steer_scale(speed_mps: float) -> float:
	var v: float = absf(speed_mps)
	if v <= _start_speed:
		return 1.0
	var decay: float = 1.0 - (_start_speed / v)
	return clampf(1.0 - (1.0 - _min_scale) * decay, _min_scale, 1.0)

## Ángulo máximo efectivo [grados] para una velocidad dada.
## Punto de integración futuro con apply_steering().
func get_effective_max_steer_deg(max_steer_deg: float, speed_mps: float) -> float:
	return max_steer_deg * get_steer_scale(speed_mps)

func get_telemetry() -> Dictionary:
	return {
		"configured": _configured,
		"steer_scale": _steer_scale,
		"speed": _last_speed,
	}
