## air_control_provider.gd — T4 / PartType 392 (PART_AIR_CONTROL)
##
## Par aéreo en yaw (con el volante) y pitch (con el acelerador), aplicado
## SÓLO sin contacto con el suelo. Réplica del bloque aéreo de
## ArcadeDriveBackend.apply_drive() (rama `is_airborne`):
##
##     τ_yaw   = up_chassis    · (-steer    · force_output)
##     τ_pitch = right_chassis · (-throttle · force_output)
##
## Mapeo de propiedades (NO se reescala force_output):
##   • force_output (950) → magnitud de par común para yaw y pitch.
##
## Criterio de "en el aire" (documentado, en orden de prioridad):
##   1. `state["grounded"]` si DriveController lo publica (fuente autoritativa).
##   2. Raycast vertical corto desde el punto de montaje (AIR_PROBE_METERS,
##      1.2 m) excluyendo el propio vehículo. Sin impacto ⇒ en el aire.
##      El alcance es corto a propósito: un vehículo a media altura no debe
##      considerarse apoyado aunque haya suelo 10 m más abajo.
##   3. Sin espacio físico disponible (cuerpo fuera del árbol): se usa
##      `state["up"].y < 0.95` como heurística de respaldo.
## No se usa `up.y` como test de contacto en el caso normal porque un vehículo
## perfectamente recto volando (up.y ≈ 1.0) debe conservar el control aéreo.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")

## Distancia del sondeo de suelo, en metros.
const AIR_PROBE_METERS: float = 1.2

## Umbral de entrada mínima para no aplicar pares por ruido de stick.
const INPUT_DEADZONE: float = 0.05

## Identidad declarada de la pieza. `build_for()` siempre asigna `part_type`
## antes de llamar a `setup()`; si aquí llega 0 el provider se instanció por una
## ruta que se saltó el registro, y sus propiedades serían las de `get_props(0)`
## (todas a cero): un bloque inerte que parece funcionar. Se falla explícito.
const EXPECTED_PART_TYPE: int = 392

var _torque_nm: float = 0.0
var _airborne: bool = false
var _using_fallback: bool = false
var _configured: bool = false

func get_provider_id() -> String:
	return "air_control"

func setup(_ctx: Dictionary) -> void:
	if part_type != EXPECTED_PART_TYPE:
		push_error(("AirControl: part_type=%d (esperado %d). El provider se "
			+ "instanció fuera de BlockRegistry; queda inerte.") % [part_type, EXPECTED_PART_TYPE])
		_configured = false
		return
	var props = PartData.get_props(part_type)
	# force_output se usa tal cual: es la magnitud de par en N·m.
	_torque_nm = props.force_output
	_configured = true

func apply(_delta: float, state: Dictionary) -> void:
	if not _configured:
		return
	if chassis == null or not chassis.is_inside_tree():
		return

	_airborne = _is_airborne(state)
	if not _airborne:
		return

	var up_chassis: Vector3 = state.get("up", chassis.global_transform.basis.y) as Vector3
	if up_chassis.length_squared() < 0.0001:
		return
	up_chassis = up_chassis.normalized()
	var right_chassis: Vector3 = chassis.global_transform.basis.x.normalized()

	var steer: float = float(state.get("steer", 0.0))
	var throttle: float = float(state.get("throttle", 0.0))

	if absf(steer) > INPUT_DEADZONE:
		apply_torque(up_chassis * (-steer * _torque_nm))
	if absf(throttle) > INPUT_DEADZONE:
		apply_torque(right_chassis * (-throttle * _torque_nm))

func get_telemetry() -> Dictionary:
	return {
		"configured": _configured,
		"airborne": _airborne,
		"probing": _using_fallback,
		"torque_nm": _torque_nm,
	}

# ─── Detección de aire ─────────────────────────────────────────────────────

func _is_airborne(state: Dictionary) -> bool:
	_using_fallback = false

	# 1. Fuente autoritativa si está disponible.
	if state.has("grounded"):
		return not bool(state["grounded"])

	# 2. Raycast vertical corto.
	var hit: Dictionary = raycast_mount(Vector3.DOWN, AIR_PROBE_METERS)
	if not hit.is_empty():
		return false
	# Sin impacto: distinguir "aire real" de "raycast no ejecutable".
	if chassis != null and chassis.is_inside_tree() and chassis.get_world_3d() != null:
		return true

	# 3. Respaldo por inclinación (sin espacio físico).
	_using_fallback = true
	var up_chassis: Vector3 = state.get("up", Vector3.UP) as Vector3
	return up_chassis.y < 0.95
