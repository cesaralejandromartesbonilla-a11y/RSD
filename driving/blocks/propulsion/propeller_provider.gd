## propeller_provider.gd — T1 / PartType 383 PART_PROP_BLOCK
##
## Hélice que gira con el viento relativo: empuja SIEMPRE, sin acelerador, pero
## pierde empuje a medida que la velocidad relativa del aire se acerca al paso
## teórico de la hélice (`curve_speed`).
##
##   F = force_output * clamp(1 - airspeed/curve_speed, 0, 1)      (sin throttle)
##
## DIFERENCIA CON 382 (PART_ROCKET_ENGINE):
##   La curva es idéntica, lo que cambia es la fuente de energía. El cohete se
##   enciende con el acelerador y es un empujón grande y relativamente
##   persistente (curve_speed alto: mantiene empuje hasta bien avanzada la
##   recta). La hélice no tiene interruptor: mientras el vehículo se mueva
##   despacio, el aire que pasa por el disco la hace girar y empuja; en cuanto el
##   vehículo iguala su paso teórico (curve_speed bajo, 35 m/s) el empuje se
##   anula y la hélice queda en bandera. Es una fuente de "empuje de arranque",
##   no de velocidad punta.

extends "res://driving/blocks/force_provider.gd"

const Util = preload("res://driving/blocks/propulsion/propulsion_util.gd")

var _last_force: float = 0.0
var _last_factor: float = 0.0

func get_provider_id() -> String:
	return "propeller"

func apply(_delta: float, state: Dictionary) -> void:
	# Sin throttle a propósito: la hélice molinetea por sí sola.
	var factor := Util.speed_factor(
		Util.airspeed(state), Util.curve_speed(config, part_type))
	var f := Util.force_output(config, part_type) * factor
	_last_factor = factor
	if f <= 0.0:
		_last_force = 0.0
		return
	apply_force_at_mount(thrust_direction() * f)
	_last_force = f

func get_telemetry() -> Dictionary:
	return {"force_n": _last_force, "active": _last_force > 0.0, "factor": _last_factor}
