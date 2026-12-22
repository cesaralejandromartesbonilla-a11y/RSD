## propulsion_util.gd — T1 helper compartido (NO es un ForceProvider)
##
## Centraliza las lecturas de `state` y de PartData para que los cinco providers
## de propulsión no dupliquen la misma lógica. Es stateless: sólo funciones
## estáticas, sin estado mutable, para que varias instancias lo compartan sin
## efectos cruzados.
##
## Contrato de `state` (lo construye DriveController):
##   delta, speed, speed_abs, velocity, up, forward, throttle, steer, brake

extends RefCounted

const PartData = preload("res://core/part_data.gd")

## Props de PartData para este provider. Usa el config si existe; si no, el
## part_type. Así los tests pueden instanciar un provider sin PartConfig.
static func _props(config, part_type: int):
	var t: int = int(config.part_type) if config != null else part_type
	return PartData.get_props(t)

## Empuje nominal en Newtons (ya en unidades físicas, NO se reescala).
static func force_output(config, part_type: int) -> float:
	var p = _props(config, part_type)
	return p.force_output if p != null else 0.0

## Velocidad característica de la curva de caída (m/s). 0 = sin caída.
static func curve_speed(config, part_type: int) -> float:
	var p = _props(config, part_type)
	return p.curve_speed if p != null else 0.0

## Acelerador efectivo: sólo la parte positiva. Sin acelerador no hay empuje.
static func throttle_positive(state: Dictionary) -> float:
	return maxf(0.0, float(state.get("throttle", 0.0)))

## Velocidad relativa del aire (magnitud). Prefiere el vector velocidad para
## capturar también el movimiento vertical; si no lo hay, usa `speed`.
static func airspeed(state: Dictionary) -> float:
	var v = state.get("velocity", null)
	if v is Vector3:
		return (v as Vector3).length()
	if state.has("speed"):
		return absf(float(state["speed"]))
	return absf(float(state.get("speed_abs", 0.0)))

## Factor de degradación por velocidad: 1 a 0 m/s, 0 a `cs` y más allá.
static func speed_factor(speed: float, cs: float) -> float:
	if cs <= 0.0:
		return 1.0
	return clampf(1.0 - speed / cs, 0.0, 1.0)

## ¿El vehículo está en el aire? DriveController no publica `grounded` en el
## state de Wave 0, así que lo inferimos del vector up del chasis: si deja de
## apuntar mayoritariamente hacia arriba, está inclinado/vuelo.
## Si en el futuro el state incluye `grounded`, se respeta ese dato.
static func is_airborne(state: Dictionary) -> bool:
	if state.has("grounded"):
		return not bool(state["grounded"])
	var up = state.get("up", null)
	if up is Vector3:
		return (up as Vector3).normalized().y < 0.85
	return false
