## drive_wheel_utils.gd
## Utilidades compartidas de ruedas, motores de junta y resistencia a la rodadura.
## Evita duplicar cálculos de radio real, slip ratio y estado de HingeJoint3D
## entre DriveController, SimDriveBackend y el futuro ArcadeDriveBackend.

class_name DriveWheelUtils
extends RefCounted

## Radio real de colisión de una rueda (CylinderShape3D o SphereShape3D);
## fallback al valor indicado si la forma no es reconocible.
static func get_real_radius(wb: RigidBody3D, fallback: float = 0.5) -> float:
	if wb == null or not is_instance_valid(wb):
		return fallback
	for child in wb.get_children():
		if child is CollisionShape3D:
			var col := child as CollisionShape3D
			if col.shape is CylinderShape3D:
				return (col.shape as CylinderShape3D).radius
			if col.shape is SphereShape3D:
				return (col.shape as SphereShape3D).radius
	return fallback

## Promedio de velocidad angular de todas las ruedas válidas.
static func get_average_wheel_speed(wheel_bodies: Array[RigidBody3D]) -> float:
	var sum: float = 0.0
	var count: int = 0
	for wb in wheel_bodies:
		if is_instance_valid(wb):
			sum += wb.angular_velocity.length()
			count += 1
	return (sum / float(count)) if count > 0 else 0.0

## Ratio de deslizamiento normalizado [0, 1] usando radio efectivo de rueda.
static func compute_slip_ratio(avg_wheel_spd: float, wheel_radius: float, fwd_speed: float) -> float:
	return clampf(absf(avg_wheel_spd * wheel_radius - absf(fwd_speed)) / 4.0, 0.0, 1.0)

## Activa o desactiva el motor de una HingeJoint3D limpiando su impulso al apagarlo.
static func set_motor_active(joint: HingeJoint3D, active: bool) -> void:
	joint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, active)
	if not active:
		joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, 0.0)

## Aplica velocidad objetivo e impulso máximo a un motor articular en un solo paso.
static func set_motor_drive(joint: HingeJoint3D, target_vel: float, max_impulse: float) -> void:
	joint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
	joint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, target_vel)
	joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, max_impulse)

## Aplica resistencia a la rodadura C_rr (F_rr = m * g * C_rr) en el plano horizontal.
static func apply_rolling_resistance(chassis: RigidBody3D, crr: float) -> void:
	if chassis == null or not is_instance_valid(chassis):
		return
	var horiz_vel := Vector3(chassis.linear_velocity.x, 0.0, chassis.linear_velocity.z)
	if horiz_vel.length() > 0.15:
		var rolling_force := -horiz_vel.normalized() * (chassis.mass * 9.81 * crr)
		chassis.apply_central_force(rolling_force)

## Curva de potencia por defecto (par dinámico vs RPM).
static func create_default_motor_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.35))   # Ralentí
	c.add_point(Vector2(0.55, 1.0))   # Par máximo a medio régimen
	c.add_point(Vector2(1.0, 0.65))   # Caída a altas RPM
	return c

## Curva de tracción por defecto (adherencia vs deslizamiento).
static func create_default_traction_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.85))   # Rodadura pura
	c.add_point(Vector2(0.25, 1.0))   # Pico de agarre
	c.add_point(Vector2(0.60, 0.80))  # Deslizamiento moderado
	c.add_point(Vector2(1.0, 0.60))   # Derrape saturado
	return c
