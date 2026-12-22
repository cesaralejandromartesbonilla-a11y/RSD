## hover_provider.gd — PART_HOVER_BLOCK (385) — Track T2
##
## Cojín de aire: lanza un raycast hacia abajo (-Y global) desde el punto de
## montaje. La altura objetivo es `curve_speed` y el alcance `effect_radius`.
## La fuerza es elástica y proporcional al déficit de altura:
##
##     F_y = force_output * clamp((h_target - d) / h_target, 0, 1)
##
## Se añade un término de amortiguación proporcional a la velocidad vertical
## descendente (derivado del criterio de amortiguación crítico c = 2ζ√(km)).
## Si no hay suelo dentro del alcance no se aplica ninguna fuerza.
##
## Convenio de altura: `d` se mide desde el PUNTO DE MONTAJE del bloque hasta
## el impacto, en metros. Por encima de `h_target` el bloque no empuja.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")

## Fracción de altura por defecto si PartData no la define.
const DEFAULT_TARGET_HEIGHT := 0.9
const DEFAULT_RAY_LENGTH := 1.6
## ζ de la amortiguación vertical (0 = sin damping, 1 = crítico).
const DAMPING_ZETA := 0.55

var _max_force: float = 0.0
var _target_height: float = DEFAULT_TARGET_HEIGHT
var _ray_length: float = DEFAULT_RAY_LENGTH
var _damping: float = 0.0          # N·s/m

# Telemetría del último tick.
var _hover_dist: float = -1.0
var _force_n: float = 0.0
var _active: bool = false

func get_provider_id() -> String:
	return "lift_hover"

func setup(_ctx: Dictionary) -> void:
	var props := PartData.get_props(part_type)
	_max_force = maxf(props.force_output, 0.0)
	_target_height = maxf(props.curve_speed, 0.05)
	_ray_length = maxf(props.effect_radius, _target_height)

	# Amortiguación vertical: c = 2·ζ·√(k·m), con k = F_max / h_target.
	if _max_force > 0.0:
		var k: float = _max_force / _target_height
		var m_eff: float = 1.0
		if chassis != null:
			m_eff = maxf(chassis.mass, 1.0)
		_damping = 2.0 * DAMPING_ZETA * sqrt(k * m_eff)

func apply(_delta: float, _state: Dictionary) -> void:
	_hover_dist = -1.0
	_force_n = 0.0
	_active = false

	if chassis == null or not chassis.is_inside_tree() or _max_force <= 0.0:
		return

	# El contract excluye el RID del chasis y sus colliders hijos.
	var hit := raycast_mount(Vector3.DOWN, _ray_length)
	if hit.is_empty():
		return  # Sin suelo en rango: no se aplica fuerza.

	_active = true

	var mount_world: Vector3 = chassis.global_transform * local_pos
	var hit_pos: Vector3 = hit.get("position", mount_world)
	_hover_dist = clampf(mount_world.distance_to(hit_pos), 0.0, _ray_length)

	var factor: float = clampf((_target_height - _hover_dist) / _target_height, 0.0, 1.0)
	var force: float = _max_force * factor

	# Damping sólo si el bloque está descendiendo (evita oscilación sostenida).
	if factor > 0.0 and _damping > 0.0:
		var v_desc: float = -point_velocity().y
		if v_desc > 0.0:
			force += minf(_damping * v_desc, _max_force)

	if force <= 0.0:
		return
	apply_force_at_mount(Vector3.UP * force)
	_force_n = force

func get_telemetry() -> Dictionary:
	return {
		"hover_dist": _hover_dist,
		"force_n": _force_n,
		"active": _active,
	}
