## drive_transmission_wear.gd
## Simulación de fatiga y rotura mecánica de engranajes por sobrepar ("Déjame Fallar y Repetir").
## Desacopla la lógica de fallo físico de DriveController.

class_name DriveTransmissionWear
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const DriveWheelUtils = preload("res://driving/drive_wheel_utils.gd")

var _broken_gears: Dictionary = {}   ## PartConfig -> bool
var _gear_fatigue: Dictionary = {}   ## PartConfig -> float
var is_broken: bool = false
var broken_summary: String = ""
var broken_ratio_display: String = "💥 ¡ROTURA DE TRANSMISIÓN!"

func reset() -> void:
	_broken_gears.clear()
	_gear_fatigue.clear()
	is_broken = false
	broken_summary = ""
	broken_ratio_display = "💥 ¡ROTURA DE TRANSMISIÓN!"

## Avanza fatiga; devuelve true si algún engranaje se rompió en este tick.
func step(
	delta: float,
	throttle_abs: float,
	has_engine: bool,
	powertrain_result,
	gear_rotators: Array[Dictionary],
	traction_joints: Array[HingeJoint3D],
	chassis: RigidBody3D,
	owner_node: Node
) -> bool:
	if is_broken or powertrain_result == null or not powertrain_result.is_overstressed:
		return false
	if throttle_abs <= 0.05 or not has_engine:
		return false

	for g in powertrain_result.overstressed_gears:
		var gear_cfg: PartConfig = g as PartConfig
		if _broken_gears.has(gear_cfg):
			continue
		var t_gear: float = float(powertrain_result.gear_torques.get(gear_cfg, 0.0))
		var t_limit: float = PartData.get_gear_max_torque(gear_cfg.part_type)
		if t_limit > 0.0 and t_gear > t_limit:
			var fatigue: float = float(_gear_fatigue.get(gear_cfg, 0.0)) + delta
			_gear_fatigue[gear_cfg] = fatigue
			var break_threshold: float = 0.08 if t_gear >= (t_limit * 1.5) else 0.35
			if fatigue >= break_threshold:
				_break_gear(gear_cfg, t_gear, t_limit, powertrain_result, gear_rotators, traction_joints, chassis, owner_node)
				return true
	return false

func _break_gear(
	gear_cfg: PartConfig,
	t_gear: float,
	t_limit: float,
	powertrain_result,
	gear_rotators: Array[Dictionary],
	traction_joints: Array[HingeJoint3D],
	chassis: RigidBody3D,
	owner_node: Node
) -> void:
	_broken_gears[gear_cfg] = true
	is_broken = true
	var p_name: String = PartData.get_part_name(gear_cfg.part_type)
	broken_summary = "Cizallamiento en %s (%.0f Nm > %.0f Nm límite)" % [p_name, t_gear, t_limit]
	broken_ratio_display = "💥 ¡ROTURA DE %s!" % p_name.to_upper()

	if powertrain_result != null:
		powertrain_result.powered_wheel_indices.clear()
		powertrain_result.total_torque = 0.0

	for entry in gear_rotators:
		entry["speed_mult"] = 0.0
	for joint in traction_joints:
		if is_instance_valid(joint):
			DriveWheelUtils.set_motor_active(joint, false)

	var target_entry: Dictionary = {}
	for entry in gear_rotators:
		if entry.get("config") == gear_cfg:
			target_entry = entry
			break

	var visual_node: Node3D = target_entry.get("visual") as Node3D
	if visual_node != null and is_instance_valid(visual_node):
		var orig_trans := visual_node.global_transform if visual_node.is_inside_tree() else visual_node.transform
		var old_parent := visual_node.get_parent()
		if old_parent != null:
			old_parent.remove_child(visual_node)

		var broken_body := RigidBody3D.new()
		broken_body.name = "BrokenGear_%d" % gear_cfg.compute_hash()
		broken_body.global_transform = orig_trans
		broken_body.mass = PartData.get_mass(gear_cfg.part_type)
		broken_body.can_sleep = false

		var pmat := PhysicsMaterial.new()
		pmat.friction = 0.8
		pmat.bounce = 0.45
		broken_body.physics_material_override = pmat

		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		var g_rad: float = float(PartData.get_gear_radius(gear_cfg.part_type)) * (0.5 * 0.33)
		cyl.radius = maxf(0.12, g_rad)
		cyl.height = 0.15
		col.shape = cyl
		broken_body.add_child(col)

		visual_node.position = Vector3.ZERO
		broken_body.add_child(visual_node)

		var vroot := owner_node.get_parent() if owner_node != null else null
		if vroot != null and is_instance_valid(vroot):
			vroot.add_child(broken_body)
		elif owner_node != null and owner_node.get_tree() != null and owner_node.get_tree().current_scene != null:
			owner_node.get_tree().current_scene.add_child(broken_body)

		if chassis != null and is_instance_valid(chassis):
			chassis.add_collision_exception_with(broken_body)
			broken_body.add_collision_exception_with(chassis)

		var base_vel := chassis.linear_velocity if (chassis != null and is_instance_valid(chassis)) else Vector3.ZERO
		broken_body.linear_velocity = base_vel + Vector3(randf_range(-2.0, 2.0), randf_range(3.0, 6.0), randf_range(-2.0, 2.0))
		broken_body.angular_velocity = Vector3(randf_range(-25.0, 25.0), randf_range(-25.0, 25.0), randf_range(-25.0, 25.0))
		print("[DriveController] 💥 Engranaje destruido por exceso de par: %.1f Nm (Límite: %.1f Nm)" % [t_gear, t_limit])
