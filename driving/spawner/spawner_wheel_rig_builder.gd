## spawner_wheel_rig_builder.gd
## Construcción unificada de ruedas, suspensión 6DOF y mangueta de dirección.
## Elimina la triple duplicación entre isla principal, sub-cuerpos de pistón
## e islas secundarias en VehicleSpawner.

class_name SpawnerWheelRigBuilder
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")

static func add_wheel_visual(parent: Node3D, radius: float, cell_size: float, tire_compound: String = "street") -> void:
	var visual := PartMeshFactory.create_wheel_visual(radius, cell_size)
	visual.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	if tire_compound == "mud_terrain":
		visual.scale = Vector3(1.0, 1.15, 1.0)
	parent.add_child(visual)

static func create_wheel_body(
	vehicle_root: Node3D,
	w: PartConfig,
	name_str: String,
	world_pos: Vector3,
	mass_kg: float,
	pmat: PhysicsMaterial,
	cell_size: float
) -> RigidBody3D:
	var wb := RigidBody3D.new()
	wb.name = name_str
	wb.position = world_pos
	wb.mass = mass_kg
	wb.can_sleep = false
	wb.physics_material_override = pmat.duplicate()
	var tire_compound: String = PartData.get_wheel_compound(w.part_type)
	wb.set_meta("tire_compound", tire_compound)

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	var wheel_r: float = PartData.get_wheel_radius(w.part_type, w.length_in_voxels)
	cyl.radius = wheel_r
	cyl.height = cell_size * 0.38
	col.shape = cyl
	col.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
	wb.add_child(col)

	add_wheel_visual(wb, wheel_r, cell_size, tire_compound)
	vehicle_root.add_child(wb)
	return wb

## Crea opcionalmente el hub y resorte Generic6DOFJoint3D si la rueda tiene suspensión asociada.
static func attach_suspension_hub(
	vehicle_root: Node3D,
	chassis: RigidBody3D,
	wb: RigidBody3D,
	wheel_pos: Vector3,
	idx: int,
	linked_susp: PartConfig,
	local_y: float,
	graph: Node
) -> RigidBody3D:
	var hub := RigidBody3D.new()
	hub.name = "SuspHub_" + str(idx)
	hub.position = wheel_pos
	hub.mass = 10.0
	hub.can_sleep = false
	var hcol := CollisionShape3D.new()
	var hsph := SphereShape3D.new()
	hsph.radius = 0.08
	hcol.shape = hsph
	hcol.disabled = true
	hub.add_child(hcol)
	vehicle_root.add_child(hub)
	chassis.add_collision_exception_with(hub)
	hub.add_collision_exception_with(chassis)
	wb.add_collision_exception_with(hub)
	hub.add_collision_exception_with(wb)

	var sj := Generic6DOFJoint3D.new()
	sj.name = "SuspSpring_" + str(idx)
	sj.position = wheel_pos
	vehicle_root.add_child(sj)
	sj.node_a = NodePath("../" + chassis.name)
	sj.node_b = NodePath("../" + hub.name)
	var s_specs: Dictionary = PartData.get_suspension_specs(linked_susp.part_type)
	var s_set: Dictionary = graph.call("get_part_settings", linked_susp.position) if (graph != null and graph.has_method("get_part_settings")) else {}
	var s_travel: float = float(s_set.get("travel_m", s_specs["travel"]))
	var s_stiff: float = float(s_set.get("stiffness", s_specs["stiffness"]))
	var s_damp: float = float(s_set.get("damping", s_specs["damping"]))
	sj.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, -s_travel)
	sj.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, s_travel)
	sj.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	sj.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_SPRING, true)
	sj.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_SPRING_STIFFNESS, s_stiff)
	sj.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_SPRING_DAMPING, s_damp)
	wb.set_meta("linked_susp_pos", linked_susp.position)
	wb.set_meta("rest_local_y", local_y)
	return hub

## Monta la articulación de rueda (mangueta + dirección + tracción, o tracción directa).
## Devuelve { "steer_joint": HingeJoint3D or null, "traction_joint": HingeJoint3D }.
static func attach_wheel_joints(
	vehicle_root: Node3D,
	mount_body: RigidBody3D,
	wb: RigidBody3D,
	w: PartConfig,
	wheel_world_pos: Vector3,
	is_front: bool,
	is_left: bool,
	cell_size: float,
	prefix: String,
	suffix: String,
	knuckle_mass: float = 12.0,
	extra_exception_body: RigidBody3D = null
) -> Dictionary:
	if is_front:
		var offset_x: float = (0.25 * cell_size) if not is_left else (-0.25 * cell_size)
		var knuckle_pos := Vector3(wheel_world_pos.x - offset_x, wheel_world_pos.y, wheel_world_pos.z)
		var knuckle := RigidBody3D.new()
		knuckle.name = prefix + "Knuckle_" + suffix
		knuckle.position = knuckle_pos
		knuckle.mass = knuckle_mass
		knuckle.can_sleep = false
		var k_col := CollisionShape3D.new()
		var k_sph := SphereShape3D.new()
		k_sph.radius = 0.1
		k_col.shape = k_sph
		k_col.disabled = true
		knuckle.add_child(k_col)
		vehicle_root.add_child(knuckle)

		mount_body.add_collision_exception_with(knuckle)
		knuckle.add_collision_exception_with(mount_body)
		wb.add_collision_exception_with(knuckle)
		knuckle.add_collision_exception_with(wb)
		if extra_exception_body != null and extra_exception_body != mount_body:
			extra_exception_body.add_collision_exception_with(knuckle)
			knuckle.add_collision_exception_with(extra_exception_body)

		var steer_j := HingeJoint3D.new()
		steer_j.name = prefix + "SteerJ_" + suffix if prefix != "" else ("SteerJoint_" + suffix)
		steer_j.position = knuckle_pos
		steer_j.transform.basis = Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0))
		vehicle_root.add_child(steer_j)
		steer_j.node_a = NodePath("../" + mount_body.name)
		steer_j.node_b = NodePath("../" + knuckle.name)
		steer_j.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
		steer_j.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-30.0))
		steer_j.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(30.0))
		steer_j.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
		steer_j.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, 0.0)
		steer_j.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, 1500.0)
		steer_j.set_meta("wheel_pos", w.position)

		var trac_j := _create_traction_joint(vehicle_root, knuckle, wb, knuckle_pos, prefix, suffix)
		return { "steer_joint": steer_j, "traction_joint": trac_j }

	var trac_direct := _create_traction_joint(vehicle_root, mount_body, wb, wheel_world_pos, prefix, suffix)
	return { "steer_joint": null, "traction_joint": trac_direct }

static func _create_traction_joint(
	vehicle_root: Node3D,
	body_a: RigidBody3D,
	body_b: RigidBody3D,
	pos: Vector3,
	prefix: String,
	suffix: String
) -> HingeJoint3D:
	var trac_j := HingeJoint3D.new()
	trac_j.name = prefix + "TracJ_" + suffix if prefix != "" else ("TractionJoint_" + suffix)
	trac_j.position = pos
	trac_j.transform.basis = Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0))
	vehicle_root.add_child(trac_j)
	trac_j.node_a = NodePath("../" + body_a.name)
	trac_j.node_b = NodePath("../" + body_b.name)
	return trac_j
