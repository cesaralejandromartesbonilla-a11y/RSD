## thruster_provider.gd — T1 / PartType 384 PART_THRUSTER_SPACE
##
## Thruster de maniobra: empuje bajo, constante y siempre encendido. No depende
## del acelerador (en el espacio no hay acelerador que valga: se encienden y
## quedan empujando). Su función es control de actitud / corrección fina, no
## propulsión principal.
##
##   F = force_output * GIMBAL_FACTOR (nominal, constante)
##
## `GIMBAL_FACTOR` está fijado a 1.0 a propósito: `force_output` (900 N) ya es
## el empuje bajo final definido en part_data.gd, y el requisito del track es no
## reescalarlo. La constante existe para dejar documentado el punto de ajuste si
## el playtesting pide un RCS más suave.

extends "res://driving/blocks/force_provider.gd"

const Util = preload("res://driving/blocks/propulsion/propulsion_util.gd")

const GIMBAL_FACTOR: float = 1.0

var _last_force: float = 0.0

func get_provider_id() -> String:
	return "thruster_space"

func apply(_delta: float, _state: Dictionary) -> void:
	var f := Util.force_output(config, part_type) * GIMBAL_FACTOR
	if f <= 0.0:
		_last_force = 0.0
		return
	apply_force_at_mount(thrust_direction() * f)
	_last_force = f

func get_telemetry() -> Dictionary:
	return {"force_n": _last_force, "active": _last_force > 0.0}
