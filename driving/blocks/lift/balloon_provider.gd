## balloon_provider.gd — PART_AIR_BALLOON (386) — Track T2
##
## Empuje vertical constante (sin raycast ni condición de altura), como un
## globo/dirigible: aplica `force_output` Newtons hacia +Y global en cada tick.
## El valor ya está en Newtons: no se reescala.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")

var _force_n: float = 0.0
var _active: bool = false

func get_provider_id() -> String:
	return "lift_balloon"

func setup(_ctx: Dictionary) -> void:
	_force_n = maxf(PartData.get_props(part_type).force_output, 0.0)

func apply(_delta: float, _state: Dictionary) -> void:
	_active = false
	if chassis == null or not chassis.is_inside_tree() or _force_n <= 0.0:
		return
	apply_force_at_mount(Vector3.UP * _force_n)
	_active = true

func get_telemetry() -> Dictionary:
	return {
		"hover_dist": -1.0,
		"force_n": _force_n if _active else 0.0,
		"active": _active,
	}
