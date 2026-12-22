## outboard_motor_provider.gd — PART_OUTBOARD_MOTOR (402)
## Motor fuera de borda de 2 bloques de alto con empuje vectorizado y giro
## asistido (A/D) únicamente cuando la hélice/parte baja está sumergida en un
## WaterVolume.
##
## Agua F4: la hélice (`Rotor` en la malla) gira proporcionalmente al throttle
## y, con la hélice sumergida y empuje, emite una estela de espuma.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")
const WaterVolumeScript = preload("res://water/water_volume.gd")
const WaterWakeFxScript = preload("res://water/water_wake_fx.gd")

const DEFAULT_RADIUS: float = 0.65
const MAX_STEER_DEG: float = 35.0
const YAW_TORQUE_FACTOR: float = 0.95
## Velocidad angular de la hélice a throttle pleno (rad/s).
const ROTOR_SPIN_RATE: float = 34.0
## Empuje mínimo (N) para emitir estela.
const WAKE_MIN_FORCE: float = 8.0

var _max_force: float = 1350.0
var _radius: float = DEFAULT_RADIUS
var _last_force: float = 0.0
var _last_steer_deg: float = 0.0
var _visual_steer_rad: float = 0.0
var _base_visual_basis: Basis = Basis.IDENTITY
var _base_visual_captured: bool = false
var _submerged: bool = false

var _rotor: Node3D = null
var _rotor_angle: float = 0.0
var _wake: WaterWakeFxScript = null

func get_provider_id() -> String:
	return "outboard_motor"

func setup(_ctx: Dictionary) -> void:
	var props := PartData.get_props(part_type)
	_max_force = maxf(props.force_output, 0.0)
	_radius = maxf(props.effect_radius, 0.15)
	if visual_node != null and is_instance_valid(visual_node):
		_base_visual_basis = visual_node.transform.basis
		_base_visual_captured = true

func apply(delta: float, state: Dictionary) -> void:
	_last_force = 0.0
	_last_steer_deg = 0.0
	_submerged = false
	if chassis == null or not chassis.is_inside_tree() or _max_force <= 0.0:
		_stop_fx()
		return

	var throttle: float = clampf(float(state.get("throttle", 0.0)), -1.0, 1.0)
	var steer: float = clampf(float(state.get("steer", 0.0)), -1.0, 1.0)
	var steer_rad: float = steer * deg_to_rad(MAX_STEER_DEG)
	_last_steer_deg = rad_to_deg(steer_rad)

	# Giro visual del motor (siempre responde a A/D incluso fuera del agua)
	_visual_steer_rad = move_toward(_visual_steer_rad, steer_rad, deg_to_rad(210.0) * maxf(delta, 0.0001))
	if visual_node != null and is_instance_valid(visual_node):
		if not _base_visual_captured:
			_base_visual_basis = visual_node.transform.basis
			_base_visual_captured = true
		visual_node.transform.basis = _base_visual_basis * Basis(Vector3.UP, _visual_steer_rad)

	# Agua F4: la hélice gira con el motor aunque no haya agua.
	_spin_rotor(delta, throttle)
	if _wake != null and is_instance_valid(_wake):
		_wake.set_active(false)

	if absf(throttle) <= 0.05 and absf(steer) <= 0.05:
		return

	var vol = WaterVolumeScript.find_for(chassis)
	if vol == null:
		return

	# Comprobar inmersión en el bloque vecino inferior donde cuelga la hélice
	var prop_world_pos: Vector3 = chassis.global_transform * (local_pos + Vector3(0.0, -0.62, 0.0))
	var q = vol.query_at(prop_world_pos)
	if not q.is_underwater:
		return

	_submerged = true
	_ensure_wake()
	var sub_frac: float = clampf(q.depth / _radius, 0.30, 1.0)

	# Empuje vectorizado en el plano horizontal local:
	# En Godot -Z es adelante, +X es derecha; al girar a la derecha (steer > 0)
	# la popa se empuja a la izquierda (-X) para que la proa gire a la derecha.
	if absf(throttle) > 0.05:
		var local_dir := Vector3(-sin(steer_rad), 0.0, -cos(steer_rad)).normalized()
		var f: float = _max_force * sub_frac * throttle
		var world_dir: Vector3 = thrust_direction(local_dir)
		apply_force_at_mount(world_dir * f)
		_last_force = f
		if absf(f) >= WAKE_MIN_FORCE and _wake != null and is_instance_valid(_wake):
			_wake.update_at(prop_world_pos, -world_dir, absf(throttle) * sub_frac)
			_wake.set_active(true)

	# Par de guiñada (yaw) en agua para maniobrar con claridad incluso a baja velocidad
	if absf(steer) > 0.05:
		var turn_sign: float = -1.0 if throttle >= -0.05 else 1.0
		var thrust_boost: float = 0.45 + 0.55 * absf(throttle)
		var yaw_torque: float = turn_sign * steer * _max_force * YAW_TORQUE_FACTOR * sub_frac * thrust_boost
		apply_torque(chassis.global_transform.basis.y.normalized() * yaw_torque)

func get_telemetry() -> Dictionary:
	return {
		"force_n": _last_force,
		"steer_deg": _last_steer_deg,
		"active": _submerged and (absf(_last_force) > 0.01 or absf(_last_steer_deg) > 0.1),
		"submerged": _submerged,
	}

# ─── Presentación (Agua F4) ────────────────────────────────────────────────

func _spin_rotor(delta: float, throttle: float) -> void:
	_ensure_rotor()
	if _rotor == null or not is_instance_valid(_rotor):
		return
	_rotor_angle = fmod(_rotor_angle + throttle * ROTOR_SPIN_RATE * maxf(delta, 0.0001), TAU)
	_rotor.rotation.z = _rotor_angle

func _ensure_rotor() -> void:
	if _rotor != null and is_instance_valid(_rotor):
		return
	if visual_node == null or not is_instance_valid(visual_node):
		return
	_rotor = visual_node.get_node_or_null("Rotor") as Node3D

func _ensure_wake() -> void:
	if _wake != null and is_instance_valid(_wake):
		return
	if chassis == null or not chassis.is_inside_tree():
		return
	var parent: Node = chassis.get_parent()
	if parent == null:
		return
	_wake = WaterWakeFxScript.create(parent, chassis.global_position)

func _stop_fx() -> void:
	if _wake != null and is_instance_valid(_wake):
		_wake.set_active(false)