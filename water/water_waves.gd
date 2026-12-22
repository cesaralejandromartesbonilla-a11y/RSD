## water_waves.gd — Oleaje dinámico opcional (Agua F3).
##
## Fórmula ÚNICA compartida por la consulta física (`WaterVolume.query_at`) y
## el shader de superficie (`water_wave_surface.gdshader`). Dos senos
## direccionales: uno principal y otro girado 90° con menor amplitud y longitud,
## que aporta la irregularidad suave que antes se pensaba sacar de
## `FastNoiseLite` sin depender de un recurso no serializable.
##
##   h(p,t) = A · [0.72·sin(k₁·d₁·p − ω₁·t) + 0.28·sin(k₂·d₂·p − ω₂·t + 1.7)]
##
## `wave_direction` sólo usa XZ. La normal se obtiene por diferencias finitas de
## la MISMA h (no de una aproximación), así el vehículo se inclina igual que se
## ve la superficie.
##
## Este módulo es puro: sin nodos, sin estado. `time_s` lo aporta el volumen
## (`wave_time`), que también alimenta el uniform del shader.

class_name WaterWaves
extends RefCounted

const WaterProfileScript = preload("res://water/water_profile.gd")

const TAU_WAVE: float = 6.28318530718
## Reparto de amplitud entre los dos senos (suma 1.0).
const PRIMARY_AMPLITUDE: float = 0.72
const SECONDARY_AMPLITUDE: float = 0.28
## Relación de longitud/velocidad del seno secundario.
const SECONDARY_LENGTH_RATIO: float = 0.62
const SECONDARY_SPEED_RATIO: float = 1.35
const SECONDARY_PHASE: float = 1.7

## Altura de la ola (m) sobre `level_y` en `world_pos`.
static func offset_at(world_pos: Vector3, profile: WaterProfileScript, time_s: float) -> float:
	if profile == null or not profile.waves_enabled:
		return 0.0
	var c := _components(profile)
	var amplitude: float = c["amplitude"]
	var k1: float = c["k1"]
	var w1: float = c["w1"]
	var d1: Vector2 = c["d1"]
	var k2: float = c["k2"]
	var w2: float = c["w2"]
	var d2: Vector2 = c["d2"]
	var p := Vector2(world_pos.x, world_pos.z)
	var primary: float = sin(k1 * p.dot(d1) - w1 * time_s)
	var secondary: float = sin(k2 * p.dot(d2) - w2 * time_s + SECONDARY_PHASE)
	return amplitude * (PRIMARY_AMPLITUDE * primary + SECONDARY_AMPLITUDE * secondary)

## Normal de la superficie en `world_pos`, normalizada y con Y > 0.
## Diferencias finitas centradas de `offset_at` con un paso proporcional a la
## longitud de onda (ni ruido numérico ni coste excesivo).
static func normal_at(world_pos: Vector3, profile: WaterProfileScript, time_s: float) -> Vector3:
	if profile == null or not profile.waves_enabled:
		return Vector3.UP
	var eps: float = maxf(profile.wave_length * 0.02, 0.05)
	var dx: float = (offset_at(world_pos + Vector3(eps, 0.0, 0.0), profile, time_s)
		- offset_at(world_pos - Vector3(eps, 0.0, 0.0), profile, time_s)) / (2.0 * eps)
	var dz: float = (offset_at(world_pos + Vector3(0.0, 0.0, eps), profile, time_s)
		- offset_at(world_pos - Vector3(0.0, 0.0, eps), profile, time_s)) / (2.0 * eps)
	return Vector3(-dx, 1.0, -dz).normalized()

## Parámetros derivados que necesita el shader. Devuelve:
## amplitude, k1, w1, d1, k2, w2, d2.
static func _components(profile: WaterProfileScript) -> Dictionary:
	var amplitude: float = maxf(profile.wave_height, 0.0)
	var length: float = maxf(profile.wave_length, 0.01)
	var speed: float = profile.wave_speed
	var dir := Vector2(profile.wave_direction.x, profile.wave_direction.y)
	if dir.length_squared() < 0.000001:
		dir = Vector2(1.0, 0.0)
	dir = dir.normalized()

	var k1: float = TAU_WAVE / length
	var k2: float = k1 / SECONDARY_LENGTH_RATIO
	var w1: float = k1 * speed
	var w2: float = k2 * speed * SECONDARY_SPEED_RATIO
	# Perpendicular en XZ: aporta cruce de frentes sin recurso de ruido.
	var d2 := Vector2(-dir.y, dir.x)

	return {
		"amplitude": amplitude,
		"k1": k1, "w1": w1, "d1": dir,
		"k2": k2, "w2": w2, "d2": d2,
	}