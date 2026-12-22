## gyro_stabilizer_provider.gd — T4 / PartType 391 (PART_GYRO_STABILIZER)
##
## Par de enderezado hacia el "up" global. Replica la forma de
## ArcadeDriveBackend._apply_upright_stabilization() pero como bloque:
##
##     tilt_axis = up_chassis × Vector3.UP
##     ang_err   = asin(|tilt_axis|)
##     τ         = tilt_axis.normalized() · ang_err · mass · rigidity · scale
##               - (ωx, 0, ωz) · mass · damping · scale
##
## Mapeo de propiedades (NO se reescala force_output):
##   • force_output (3.2) → rigidez  (== upright_strength del backend)
##   • curve_speed  (1.8) → damping  (== upright_damping del backend)
##
## Activación: sólo si el vehículo está desestabilizado o en el aire.
## `state["up"].y` es el coseno del ángulo con la vertical global, así que
## up.y < ACTIVATION_COS (0.9 ≈ 25.8° de inclinación) es el disparador.
## El par se rampa linealmente en _ACTIVATION_RAMP para evitar chatter en el
## umbral; con el vehículo recto (up.y ≈ 1.0) el scale es exactamente 0.0 y el
## bloque NO ejerce ningún par.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")

## Coseno mínimo entre el up del chasis y la vertical global para activarse.
const ACTIVATION_COS: float = 0.9

## Ancho del rampa de activación (en unidades de coseno). Dentro de este margen
## el par crece de 0 a plena intensidad.
const _ACTIVATION_RAMP: float = 0.1

## Identidad declarada de la pieza. `build_for()` siempre asigna `part_type`
## antes de llamar a `setup()`; si aquí llega 0 el provider se instanció por una
## ruta que se saltó el registro, y sus propiedades serían las de `get_props(0)`
## (todas a cero): un bloque inerte que parece funcionar. Se falla explícito.
const EXPECTED_PART_TYPE: int = 391

var _rigidity: float = 0.0   # = force_output
var _damping: float = 0.0    # = curve_speed
var _configured: bool = false
var _last_scale: float = 0.0
var _last_torque: Vector3 = Vector3.ZERO

func get_provider_id() -> String:
	return "gyro_stabilizer"

func setup(_ctx: Dictionary) -> void:
	if part_type != EXPECTED_PART_TYPE:
		push_error(("GyroStabilizer: part_type=%d (esperado %d). El provider se "
			+ "instanció fuera de BlockRegistry; queda inerte.") % [part_type, EXPECTED_PART_TYPE])
		_configured = false
		return
	var props = PartData.get_props(part_type)
	_rigidity = props.force_output
	_damping = props.curve_speed
	_configured = true

func apply(_delta: float, state: Dictionary) -> void:
	if not _configured:
		return
	if chassis == null or not chassis.is_inside_tree():
		return

	var up_chassis: Vector3 = Vector3.UP
	if state.has("up"):
		up_chassis = state["up"] as Vector3
	else:
		up_chassis = chassis.global_transform.basis.y
	if up_chassis.length_squared() < 0.0001:
		return
	up_chassis = up_chassis.normalized()

	# ── Activación suave por inclinación ────────────────────────────────────
	var cos_tilt: float = clampf(up_chassis.dot(Vector3.UP), -1.0, 1.0)
	var scale: float = 0.0
	if cos_tilt < ACTIVATION_COS:
		scale = clampf((ACTIVATION_COS - cos_tilt) / _ACTIVATION_RAMP, 0.0, 1.0)
	_last_scale = scale
	if scale <= 0.0:
		_last_torque = Vector3.ZERO
		return

	# ── PD idéntico al backend (masa-escalado) ─────────────────────────────
	var tilt_axis: Vector3 = up_chassis.cross(Vector3.UP)
	var torque := Vector3.ZERO
	if tilt_axis.length_squared() > 0.0004:
		var ang_err: float = asin(clampf(tilt_axis.length(), 0.0, 1.0))
		var corr: Vector3 = tilt_axis.normalized() * (ang_err * chassis.mass * _rigidity * scale)
		var av: Vector3 = chassis.angular_velocity
		var damp: Vector3 = -Vector3(av.x, 0.0, av.z) * (chassis.mass * _damping * scale)
		torque = corr + damp

	_last_torque = torque
	apply_torque(torque)

func get_telemetry() -> Dictionary:
	return {
		"configured": _configured,
		"active": _last_scale > 0.0,
		"scale": _last_scale,
		"torque_nm": _last_torque.length(),
	}
