## jet_engine_provider.gd — T1 / PartType 380 PART_JET_ENGINE
##
## Empuje axial constante en la dirección de empuje del bloque (por convención
## -Z local), escalado linealmente por el acelerador. Sin acelerador no empuja.
##
##   F = force_output * maxf(0.0, throttle) * thrust_direction()

extends "res://driving/blocks/force_provider.gd"

const Util = preload("res://driving/blocks/propulsion/propulsion_util.gd")

## Último empuje aplicado, para telemetría.
var _last_force: float = 0.0

func get_provider_id() -> String:
	return "jet_engine"

func apply(_delta: float, state: Dictionary) -> void:
	var throttle := Util.throttle_positive(state)
	if throttle <= 0.0:
		_last_force = 0.0
		return
	var f := Util.force_output(config, part_type) * throttle
	apply_force_at_mount(thrust_direction() * f)
	_last_force = f

func get_telemetry() -> Dictionary:
	return {"force_n": _last_force, "active": _last_force > 0.0}
