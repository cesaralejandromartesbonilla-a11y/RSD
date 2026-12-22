## rocket_engine_provider.gd — T1 / PartType 382 PART_ROCKET_ENGINE
##
## Empuje alto pero de vida corta: se degrada linealmente con la velocidad
## relativa del aire y cae a cero al alcanzar `curve_speed`. Requiere acelerador
## (es un motor de combustión, no gira solo).
##
##   F = force_output * throttle * clamp(1 - airspeed/curve_speed, 0, 1)
##
## DIFERENCIA CON 383 (PART_PROP_BLOCK):
##   • 382 necesita `throttle > 0`; 383 empuja siempre (hélice en molinete).
##   • Ambos comparten la misma curva de caída por velocidad, pero el cohete
##     empuja mucho más (4200 N vs 1600 N) con un `curve_speed` mayor (70 vs 35),
##     es decir: el cohete es un empujón que muere lejos en la recta, la hélice
##     es un empuje modesto que muere pronto. El cohete modela combustible
##     quemado de golpe; la hélice modela un disco que pierde eficacia al
##     acercarse a su paso teórico.

extends "res://driving/blocks/force_provider.gd"

const Util = preload("res://driving/blocks/propulsion/propulsion_util.gd")

var _last_force: float = 0.0
var _last_factor: float = 0.0

func get_provider_id() -> String:
	return "rocket_engine"

func apply(_delta: float, state: Dictionary) -> void:
	var throttle := Util.throttle_positive(state)
	if throttle <= 0.0:
		_last_force = 0.0
		_last_factor = 0.0
		return
	var factor := Util.speed_factor(
		Util.airspeed(state), Util.curve_speed(config, part_type))
	var f := Util.force_output(config, part_type) * factor * throttle
	_last_factor = factor
	if f <= 0.0:
		_last_force = 0.0
		return
	apply_force_at_mount(thrust_direction() * f)
	_last_force = f

func get_telemetry() -> Dictionary:
	return {"force_n": _last_force, "active": _last_force > 0.0, "factor": _last_factor}
