## aero_common.gd — Track T3: utilidades compartidas de superficies aerodinámicas
## Dueño exclusivo: driving/blocks/aero/
##
## Sólo matemática pura (sin estado, sin nodos). Los providers de aero la usan
## para no duplicar el escalado v² ni la resolución de orientación.

extends RefCounted

## Velocidad de referencia a la que v²_norm alcanza 1.0 (m/s).
const REFERENCE_SPEED: float = 30.0
## Techo del factor v²_norm (evita pares absurdos en caída libre / exceso).
const MAX_V2_NORM: float = 1.5
## Por debajo de esta velocidad no se generan pares/ fuerzas de control.
const MIN_SPEED: float = 0.1
## Umbral de dot para considerar que un eje del bloque es inequívoco.
const AXIS_EPSILON: float = 0.25

## v²_norm = clamp((speed_abs / 30)², 0, 1.5). Escala aerodinámica estándar.
static func speed_factor_from(speed_abs: float) -> float:
	var s: float = absf(speed_abs)
	if s < MIN_SPEED:
		return 0.0
	var ratio: float = s / REFERENCE_SPEED
	return clampf(ratio * ratio, 0.0, MAX_V2_NORM)

## Igual que speed_factor_from pero leyendo directamente el `state` del tick.
static func speed_factor(state: Dictionary) -> float:
	return speed_factor_from(float(state.get("speed_abs", 0.0)))

## Eje del chasis en espacio de MUNDO a partir de un eje en espacio local.
static func chassis_axis_world(chassis: Node3D, axis_local: Vector3) -> Vector3:
	if chassis == null:
		return axis_local.normalized()
	return (chassis.global_transform.basis * axis_local).normalized()

## Up del chasis en mundo, con fallback a +Y si el state no lo trae.
static func chassis_up_world(state: Dictionary) -> Vector3:
	var up: Vector3 = state.get("up", Vector3.ZERO) as Vector3
	if up.length_squared() < 0.0001:
		up = Vector3.UP
	return up.normalized()

## Signo de montaje del bloque respecto del chasis.
##
## `local_basis` está expresado en espacio LOCAL del chasis (ver
## BlockRegistry._resolve_basis), así que el dot es invariante a la rotación
## del vehículo. Se prueba el eje primario; si es degenerado (bloque montado
## "de canto") se recurre al secundario y, en último término, a +1.
static func orientation_sign(
	local_basis: Basis,
	primary_local_axis: Vector3,
	primary_chassis_axis: Vector3,
	fallback_local_axis: Vector3 = Vector3.ZERO,
	fallback_chassis_axis: Vector3 = Vector3.ZERO
) -> float:
	var primary: float = (local_basis * primary_local_axis).dot(primary_chassis_axis)
	if absf(primary) > AXIS_EPSILON:
		return signf(primary)
	if fallback_local_axis != Vector3.ZERO:
		var secondary: float = (local_basis * fallback_local_axis).dot(fallback_chassis_axis)
		if absf(secondary) > AXIS_EPSILON:
			return signf(secondary)
	return 1.0

## Clamp simétrico de una entrada de control a [-1, 1].
static func axis_input(value: float) -> float:
	return clampf(value, -1.0, 1.0)
