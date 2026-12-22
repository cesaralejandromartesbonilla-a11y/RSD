## sim_drive_backend.gd
## Backend de simulación física basado en HingeJoint3D (mantiene la paridad exacta
## con el comportamiento histórico de DriveController en main).

class_name SimDriveBackend
extends "res://driving/backends/drive_backend.gd"

const DriveWheelUtils = preload("res://driving/drive_wheel_utils.gd")

var _max_steer_deg: float = 30.0

func get_backend_id() -> String:
	return "sim"

func on_ready(ctx: Dictionary) -> void:
	var traction_joints: Array = ctx.get("traction_joints", [])
	for joint in traction_joints:
		if is_instance_valid(joint):
			DriveWheelUtils.set_motor_active(joint as HingeJoint3D, false)

	var max_steer_deg: float = float(ctx.get("max_steer_angle_deg", 30.0))
	_max_steer_deg = max_steer_deg
	var limite_rad: float = deg_to_rad(max_steer_deg)
	var steer_joints: Array = ctx.get("steer_joints", [])
	for joint in steer_joints:
		if is_instance_valid(joint):
			var hj := joint as HingeJoint3D
			hj.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
			hj.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -limite_rad)
			hj.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, limite_rad)
			hj.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)

func apply_steering(
	steer_input: float,
	steer_joints: Array[HingeJoint3D],
	relay_steer_joints: Array[HingeJoint3D],
	input_bus: InputSystem.InputBus,
	cfg: Dictionary
) -> Dictionary:
	var steer_speed: float = float(cfg.get("steer_speed", 5.0))
	var auto_center: bool = bool(cfg.get("auto_center", true))
	var return_speed: float = float(cfg.get("return_speed", 8.0))
	var steer_force: float = float(cfg.get("steer_force", 1500.0))
	var steer_scale: float = clampf(float(cfg.get("steer_scale", 1.0)), 0.1, 1.0)
	var limite_rad: float = deg_to_rad(_max_steer_deg * steer_scale)

	var active_count: int = 0
	var first_deg: float = 0.0
	var all_joints: Array[HingeJoint3D] = []
	all_joints.append_array(steer_joints)
	all_joints.append_array(relay_steer_joints)

	for joint in all_joints:
		if not is_instance_valid(joint):
			continue
		active_count += 1
		joint.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -limite_rad)
		joint.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, limite_rad)
		var joint_steer_val: float = _resolve_joint_steer(joint, steer_input, input_bus)
		var vel: float = 0.0
		var mangueta := joint.get_node_or_null(joint.node_b) as Node3D
		var brazo := joint.get_node_or_null(joint.node_a) as Node3D
		if mangueta != null and brazo != null:
			var transform_local: Transform3D = brazo.global_transform.affine_inverse() * mangueta.global_transform
			var angulo_actual: float = transform_local.basis.get_euler().y
			if active_count == 1:
				first_deg = rad_to_deg(angulo_actual)
			if absf(joint_steer_val) > 0.05:
				vel = -steer_speed * joint_steer_val
			elif auto_center and absf(angulo_actual) > 0.01:
				vel = angulo_actual * return_speed
		elif absf(joint_steer_val) > 0.05:
			vel = -steer_speed * joint_steer_val

		joint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, vel)
		joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, steer_force)

	var display: String = (
		"🎯 Dir: %d ruedas (%+.0f°)" % [active_count, first_deg]
		if active_count > 0
		else "🎯 Dir: Fija (0 ruedas)"
	)
	return { "count": active_count, "first_deg": first_deg, "display": display }

func apply_traction_and_brakes(cmd: Dictionary) -> void:
	var chassis: RigidBody3D = cmd.get("chassis")
	var traction_joints: Array = cmd.get("traction_joints", [])
	var relay_traction_joints: Array = cmd.get("relay_traction_joints", [])
	var wheel_bodies: Array = cmd.get("wheel_bodies", [])
	var wheel_brake_torques: Array = cmd.get("wheel_brake_torques", [])
	var powertrain_result = cmd.get("powertrain_result")

	var throttle: float = float(cmd.get("throttle", 0.0))
	var throttle_abs: float = absf(throttle)
	var volante: float = float(cmd.get("steer", 0.0))
	var brake: bool = bool(cmd.get("brake", false))
	var has_engine: bool = bool(cmd.get("has_engine", false))
	var is_transmission_broken: bool = bool(cmd.get("is_transmission_broken", false))
	var skid_steering_enabled: bool = bool(cmd.get("skid_steering_enabled", false))

	var avg_wheel_spd: float = float(cmd.get("avg_wheel_spd", 0.0))
	var base_torque: float = float(cmd.get("base_torque", 0.0))
	var total_wheel_force: float = float(cmd.get("total_wheel_force", 0.0))
	var grip_scale: float = float(cmd.get("grip_scale", 1.0))
	var surface_wheel_force: float = float(cmd.get("surface_wheel_force", 0.0))
	var eff_max_spd: float = float(cmd.get("eff_max_spd", 35.0))
	var rpm_progression: float = float(cmd.get("rpm_progression", 0.25))
	var dynamic_target_vel: float = float(cmd.get("dynamic_target_vel", 0.0))

	# 1. Ruedas principales
	for idx in traction_joints.size():
		var joint := traction_joints[idx] as HingeJoint3D
		if not is_instance_valid(joint):
			continue
		var is_driven: bool = (
			powertrain_result.powered_wheel_indices.has(idx)
			if powertrain_result != null
			else has_engine
		)
		if brake:
			var dedicated_brk: float = float(wheel_brake_torques[idx]) if idx < wheel_brake_torques.size() else 0.0
			if dedicated_brk > 0.0:
				DriveWheelUtils.set_motor_drive(joint, 0.0, dedicated_brk * grip_scale)
			elif has_engine and is_driven and avg_wheel_spd > 1.5:
				var engine_brk: float = clampf(base_torque * 0.35 * clampf(avg_wheel_spd / 15.0, 0.0, 1.0), 0.0, 95.0)
				DriveWheelUtils.set_motor_drive(joint, 0.0, engine_brk * grip_scale)
			else:
				DriveWheelUtils.set_motor_active(joint, false)
		elif (throttle_abs > 0.05 or (skid_steering_enabled and absf(volante) > 0.05)) and has_engine and is_driven and not is_transmission_broken:
			var w_target: float = dynamic_target_vel
			if skid_steering_enabled and idx < wheel_bodies.size() and is_instance_valid(wheel_bodies[idx]):
				var wb := wheel_bodies[idx] as RigidBody3D
				var w_local_x: float = chassis.to_local(wb.global_position).x if (chassis != null and chassis.is_inside_tree()) else wb.position.x
				var diff_cmd: float = clampf(throttle + (volante * 1.1 if w_local_x < 0.0 else -volante * 1.1), -1.0, 1.0)
				w_target = eff_max_spd * maxf(rpm_progression, 0.45) * diff_cmd
			var w_impulse: float = maxf(surface_wheel_force, total_wheel_force * 0.5) if (skid_steering_enabled and throttle_abs <= 0.05) else surface_wheel_force
			DriveWheelUtils.set_motor_drive(joint, w_target, w_impulse)
		else:
			DriveWheelUtils.set_motor_active(joint, false)

	# 2. Retransmisión a ruedas de islas conectadas por Conector de Datos (376)
	for rjoint_raw in relay_traction_joints:
		var rjoint := rjoint_raw as HingeJoint3D
		if not is_instance_valid(rjoint):
			continue
		if brake:
			DriveWheelUtils.set_motor_drive(rjoint, 0.0, 1200.0 * grip_scale)
		elif throttle_abs > 0.05 and has_engine and surface_wheel_force > 0.01 and not is_transmission_broken:
			DriveWheelUtils.set_motor_drive(rjoint, dynamic_target_vel, surface_wheel_force)
		else:
			DriveWheelUtils.set_motor_active(rjoint, false)

func _resolve_joint_steer(joint: HingeJoint3D, default_steer: float, input_bus: InputSystem.InputBus) -> float:
	if input_bus != null and joint.has_meta("wheel_pos"):
		var w_pos: Vector3i = joint.get_meta("wheel_pos")
		if input_bus.has_wire_for_port(w_pos, "steer"):
			var port_val: float = input_bus.get_port_scalar(w_pos, "steer")
			if absf(port_val) > 0.01:
				return port_val
			var wire = input_bus.get_wire_for_port(w_pos, "steer")
			return default_steer * (-1.0 if wire.inverted else 1.0)
	return default_steer
