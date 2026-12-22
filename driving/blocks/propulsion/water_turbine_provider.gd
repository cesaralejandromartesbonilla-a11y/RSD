## water_turbine_provider.gd — PART_WATER_TURBINE (401)
## Turbina / motor de agua: ejerce empuje en dirección local (-Z adelante)
## únicamente cuando está sumergida en un WaterVolume y el jugador acelera
## (o da reversa con throttle negativo).

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")
const WaterVolumeScript = preload("res://water/water_volume.gd")

const DEFAULT_RADIUS: float = 0.55

var _max_force: float = 1200.0
var _radius: float = DEFAULT_RADIUS
var _last_force: float = 0.0
var _submerged: bool = false

func get_provider_id() -> String:
	return "water_turbine"

func setup(_ctx: Dictionary) -> void:
	var props := PartData.get_props(part_type)
	_max_force = maxf(props.force_output, 0.0)
	_radius = maxf(props.effect_radius, 0.15)

func apply(_delta: float, state: Dictionary) -> void:
	_last_force = 0.0
	_submerged = false
	if chassis == null or not chassis.is_inside_tree() or _max_force <= 0.0:
		return
	var throttle: float = float(state.get("throttle", 0.0))
	if absf(throttle) <= 0.05:
		return
	var vol = WaterVolumeScript.find_for(chassis)
	if vol == null:
		return
	var world_pos: Vector3 = chassis.global_transform * local_pos
	var q = vol.query_at(world_pos)
	if not q.is_underwater:
		return
	_submerged = true
	var sub_frac: float = clampf(q.depth / _radius, 0.25, 1.0)
	var f: float = _max_force * sub_frac * clampf(throttle, -1.0, 1.0)
	if absf(f) <= 0.01:
		return
	apply_force_at_mount(thrust_direction() * f)
	_last_force = f

func get_telemetry() -> Dictionary:
	return {
		"force_n": _last_force,
		"active": _submerged and absf(_last_force) > 0.01,
		"submerged": _submerged,
	}
