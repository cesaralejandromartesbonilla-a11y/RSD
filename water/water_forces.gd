## water_forces.gd — Arrastre hidrodinámico y corriente (Agua F2).
##
## Contrato de `ROADMAP_SEED_WATER_SYSTEM.md` §3.4 / `WaterProfile`.
##
## Este módulo es PURO: no toca nodos ni el servidor de física. Recibe el
## estado del chasis y los parámetros del perfil y devuelve una **aceleración**
## (N/kg) que `DriveController` multiplica por la masa y aplica como fuerza
## central. Mantenerlo como función estática tiene dos ventajas:
##   • Se puede probar a 60 Hz en headless sin montar un RigidBody3D.
##   • No duplica la fórmula entre Sim y Arcade: ambos backends pasan por aquí.
##
## ── Fórmula ───────────────────────────────────────────────────────────────
## Se calcula sobre la velocidad RELATIVA al fluido (`v - current`), así una
## embarcación sin empuje acaba derivando a la velocidad de la corriente: el
## arrastre lineal actúa como amortiguador hacia `current`, no hacia cero.
##
## La resistencia se descompone en los ejes horizontales del chasis:
##   • Longitudinal (morro↔popa): `drag_linear`, `drag_quadratic`.
##   • Lateral (costado↔costado): los mismos coeficientes por
##     `drag_lateral_multiplier`. Más resistencia lateral = los botes no
##     derrapan y giran limpio con el timón.
##   • Vertical: `drag_vertical_multiplier`, para que el chasis no caiga como
##     una piedra cuando se sumerge (los flotadores 387 siguen sumando aparte).
##
## `|v|·v` implementa el término cuadrático con signo correcto en ambos
## sentidos de marcha.

class_name WaterForces
extends RefCounted

const WaterProfileScript = preload("res://water/water_profile.gd")

## Calado (m) a partir del cual la inmersión cuenta como total (1.0). El centro
## de masa del chasis suele quedar ~1 m bajo la lámina al flotar.
const FULL_SUBMERSION_DEPTH := 1.0

## Fracción de inmersión 0..1 a partir del calado del centro de masa.
static func submersion_fraction(depth: float, full_depth: float = FULL_SUBMERSION_DEPTH) -> float:
	if depth <= 0.0 or full_depth <= 0.0:
		return 0.0
	return clampf(depth / full_depth, 0.0, 1.0)

## Aceleración hidrodinámica en coordenadas de mundo (m/s²).
##
## - `velocity`: velocidad lineal del chasis (m/s).
## - `basis`: `global_transform.basis` del chasis (forward = -Z, right = +X).
## - `current`: corriente del volumen; su Y se ignora (agua horizontal).
## - `submerged`: fracción 0..1 devuelta por `submersion_fraction()`.
## - `profile`: perfil de agua con los coeficientes de arrastre.
##
## Devuelve `Vector3.ZERO` si no hay perfil, si no hay inmersión o si el perfil
## tiene todos los coeficientes a cero (agua "sin fricción").
static func compute_acceleration(
	velocity: Vector3,
	basis: Basis,
	current: Vector3,
	submerged: float,
	profile: WaterProfileScript
) -> Vector3:
	if profile == null or submerged <= 0.0:
		return Vector3.ZERO

	var flow := Vector3(current.x, 0.0, current.z)
	var v_rel: Vector3 = velocity - flow

	var axes := _horizontal_axes(basis)
	var fwd: Vector3 = axes[0]
	var right: Vector3 = axes[1]

	var v_fwd: float = v_rel.dot(fwd)
	var v_lat: float = v_rel.dot(right)
	var v_up: float = v_rel.y

	var lin: float = maxf(profile.drag_linear, 0.0)
	var quad: float = maxf(profile.drag_quadratic, 0.0)
	var lat_m: float = maxf(profile.drag_lateral_multiplier, 0.0)
	var vert_m: float = maxf(profile.drag_vertical_multiplier, 0.0)

	var a_fwd: float = -(lin * v_fwd + quad * absf(v_fwd) * v_fwd)
	var a_lat: float = -(lin * lat_m * v_lat + quad * lat_m * absf(v_lat) * v_lat)
	var a_up: float = -(lin * vert_m * v_up + quad * vert_m * absf(v_up) * v_up)

	# Factor de inmersión: sin él un coche rozando la lámina frenaría como si
	# estuviera completamente hundido.
	return (fwd * a_fwd + right * a_lat + Vector3.UP * a_up) * submerged

## Ejes ortogonales horizontalizados del chasis.
##
## Se toma el morro (-Z) proyectado a XZ y se reconstruye el costado como
## `forward × UP` (que da +X para un chasis alineado con el mundo). Si el
## chasis está casi vertical (pitch ≈ ±90°) la proyección degenera: se cae a
## los ejes mundiales para no amplificar ruido numérico.
static func _horizontal_axes(basis: Basis) -> Array[Vector3]:
	var fwd: Vector3 = -basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.000001:
		fwd = Vector3(0.0, 0.0, -1.0)
	else:
		fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP)
	if right.length_squared() < 0.000001:
		right = Vector3(1.0, 0.0, 0.0)
	else:
		right = right.normalized()
	var out: Array[Vector3] = [fwd, right]
	return out