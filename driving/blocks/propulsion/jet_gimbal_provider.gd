## jet_gimbal_provider.gd — T1 / PartType 381 PART_JET_GIMBAL
##
## Igual que el jet 380 en magnitud, pero la tobera es orientable: el vector de
## empuje se rota respecto al eje del bloque antes de aplicarse.
##
##   yaw   = steer   * MAX_YAW_DEG    (siempre, es el control direccional)
##   pitch = throttle * MAX_PITCH_DEG (sólo en el aire; en suelo la tobera
##                                     queda horizontal para no empujar al cielo)
##
## Construcción de la dirección: NO se usa una rotación de Euler sobre la Basis
## del bloque (el orden de ejes haría que el pitch se mezclara con el yaw cuando
## el bloque está inclinado). En su lugar se rota el eje local con Quaternion
## sobre los ejes locales del propio bloque y luego se transforma a mundo:
##
##   local_dir = Quaternion(local_up, yaw) * Quaternion(local_right, pitch) * -Z
##   world_dir = chassis.basis * local_basis * local_dir
##
## Así el giro es siempre respecto a los ejes físicos de la tobera, no a los del
## mundo, y el resultado coincide con thrust_direction(local_dir).

extends "res://driving/blocks/force_provider.gd"

const Util = preload("res://driving/blocks/propulsion/propulsion_util.gd")

const MAX_YAW_DEG: float = 25.0
const MAX_PITCH_DEG: float = 25.0

const AXIS_LOCAL := Vector3(0.0, 0.0, -1.0)

var _last_force: float = 0.0
var _last_yaw_deg: float = 0.0
var _last_pitch_deg: float = 0.0

func get_provider_id() -> String:
	return "jet_gimbal"

## Vector de empuje unitario en espacio local del bloque, ya orientado por la
## tobera. Expuesto aparte para poder testear la cinemática del gimbal sin
## depender de la simulación.
func gimbal_local_direction(throttle: float, steer: float, airborne: bool) -> Vector3:
	var yaw_deg := clampf(steer, -1.0, 1.0) * MAX_YAW_DEG
	var pitch_deg := 0.0
	if airborne:
		pitch_deg = clampf(throttle, 0.0, 1.0) * MAX_PITCH_DEG

	_last_yaw_deg = yaw_deg
	_last_pitch_deg = pitch_deg

	var q_yaw := Quaternion(Vector3.UP, deg_to_rad(yaw_deg))
	var q_pitch := Quaternion(Vector3.RIGHT, deg_to_rad(pitch_deg))
	return (q_yaw * q_pitch * AXIS_LOCAL).normalized()

func apply(_delta: float, state: Dictionary) -> void:
	var throttle := Util.throttle_positive(state)
	if throttle <= 0.0:
		_last_force = 0.0
		_last_yaw_deg = 0.0
		_last_pitch_deg = 0.0
		return
	var steer := clampf(float(state.get("steer", 0.0)), -1.0, 1.0)
	var airborne := Util.is_airborne(state)
	var local_dir := gimbal_local_direction(throttle, steer, airborne)
	var f := Util.force_output(config, part_type) * throttle
	apply_force_at_mount(thrust_direction(local_dir) * f)
	_last_force = f

func get_telemetry() -> Dictionary:
	return {
		"force_n": _last_force,
		"active": _last_force > 0.0,
		"yaw_deg": _last_yaw_deg,
		"pitch_deg": _last_pitch_deg,
	}
