## spawner_piston_builder.gd
## Construcción de actuadores lineales de pistón (92, 139, 140) y sub-cuerpos
## articulados conectados a la punta del pistón.

class_name SpawnerPistonBuilder
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const DataBridgeSolver = preload("res://core/data_bridge_solver.gd")
const InputSystem = preload("res://core/input_system.gd")
const SpawnerWheelRigBuilder = preload("res://driving/spawner/spawner_wheel_rig_builder.gd")

static func build_piston_actuators(
	vehicle_root: Node3D,
	chassis: RigidBody3D,
	configs: Array,
	main_configs: Array,
	piston_subbodies: Dictionary,
	hose_list: Array,
	centroid: Vector3,
	world_pos: Vector3,
	cell_size: float,
	micro_cell_size: float,
	pmat: PhysicsMaterial,
	input_bus: InputSystem.InputBus,
	graph: Node,
	part_body_map: Dictionary,
	wheel_bodies: Array[RigidBody3D],
	steer_joints: Array[HingeJoint3D],
	traction_joints: Array[HingeJoint3D],
	wheel_brake_torques: Array[float],
	secondary_bodies: Array[RigidBody3D]
) -> Array[Dictionary]:
	var subbody_groups: Array = [main_configs]
	var subbody_group_idx: Dictionary = {}
	for c_raw in configs:
		var pc_g := c_raw as PartConfig
		if pc_g != null and piston_subbodies.has(pc_g):
			subbody_group_idx[pc_g] = subbody_groups.size()
			subbody_groups.append(piston_subbodies[pc_g])
	var linked_subbodies: Array[int] = DataBridgeSolver.get_data_linked_island_indices(subbody_groups, hose_list)

	var actuators: Array[Dictionary] = []
	var p_idx: int = 0
	for c_raw in configs:
		var pc := c_raw as PartConfig
		if pc == null or not PartData.is_piston(pc.part_type):
			continue
		var lp_p: Vector3 = (Vector3(pc.position) - centroid) * micro_cell_size
		var p_world_pos: Vector3 = world_pos + lp_p
		var specs: Dictionary = PartData.get_piston_specs(pc.part_type)
		var pset: Dictionary = graph.call("get_part_settings", pc.position) if (graph != null and graph.has_method("get_part_settings")) else {}
		var base_jtype: String = str(pset.get("base_joint", "none"))
		var tip_jtype: String = str(pset.get("tip_joint", "none"))
		var stroke_m: float = float(pset.get("stroke_m", specs["stroke"]))

		var anchor_body: RigidBody3D = chassis
		var base_mount: RigidBody3D = null
		if base_jtype != "none":
			base_mount = _create_mount_body(vehicle_root, "PistonBaseMount_" + str(p_idx), p_world_pos, pc.direction, 0.06, true)
			chassis.add_collision_exception_with(base_mount)
			base_mount.add_collision_exception_with(chassis)
			create_piston_rot_joint(vehicle_root, chassis, base_mount, p_world_pos, base_mount.basis, base_jtype, str(pset.get("base_axis", "X")), float(pset.get("base_angle", 45.0 if base_jtype == "hinge" else 20.0)), "PistonBaseJoint_" + str(p_idx))
			anchor_body = base_mount

		var phead := RigidBody3D.new()
		phead.name = "PistonHead_" + str(p_idx)
		phead.position = p_world_pos
		phead.mass = 8.0
		phead.can_sleep = false
		PartMeshFactory._apply_direction_orientation(phead, pc.direction)
		var ph_col := CollisionShape3D.new()
		var ph_cyl := CylinderShape3D.new()
		ph_cyl.radius = cell_size * 0.20
		ph_cyl.height = cell_size * 0.45
		ph_col.shape = ph_cyl
		phead.add_child(ph_col)
		vehicle_root.add_child(phead)
		chassis.add_collision_exception_with(phead)
		phead.add_collision_exception_with(chassis)
		if base_mount != null:
			base_mount.add_collision_exception_with(phead)
			phead.add_collision_exception_with(base_mount)

		var p_joint := Generic6DOFJoint3D.new()
		p_joint.name = "PistonJoint_" + str(p_idx)
		p_joint.position = p_world_pos
		PartMeshFactory._apply_direction_orientation(p_joint, pc.direction)
		vehicle_root.add_child(p_joint)
		p_joint.node_a = NodePath("../" + anchor_body.name)
		p_joint.node_b = NodePath("../" + phead.name)
		p_joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
		p_joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, stroke_m)
		p_joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)

		var mount_tip: RigidBody3D = phead
		if tip_jtype != "none":
			var ptip := _create_mount_body(vehicle_root, "PistonTip_" + str(p_idx), p_world_pos, pc.direction, cell_size * 0.16, false)
			chassis.add_collision_exception_with(ptip)
			ptip.add_collision_exception_with(chassis)
			phead.add_collision_exception_with(ptip)
			ptip.add_collision_exception_with(phead)
			create_piston_rot_joint(vehicle_root, phead, ptip, p_world_pos, phead.basis, tip_jtype, str(pset.get("tip_axis", "X")), float(pset.get("tip_angle", 45.0 if tip_jtype == "hinge" else 20.0)), "PistonTipJoint_" + str(p_idx))
			mount_tip = ptip

		if piston_subbodies.has(pc):
			var is_linked: bool = linked_subbodies.has(int(subbody_group_idx.get(pc, -1)))
			_attach_subbody_parts(
				vehicle_root, chassis, mount_tip, pc, piston_subbodies[pc], p_idx, is_linked,
				centroid, world_pos, cell_size, micro_cell_size, pmat, input_bus,
				part_body_map, wheel_bodies, steer_joints, traction_joints, wheel_brake_torques, secondary_bodies
			)

		var p_vis: Node3D = null
		for ch in chassis.get_children():
			if ch.has_node("PistonRod") and ch.position.distance_to(lp_p) < 0.05:
				p_vis = ch as Node3D
				break
		actuators.append({
			"joint": p_joint, "anchor": anchor_body, "base_mount": base_mount, "head": phead,
			"vis": p_vis, "rod": p_vis.get_node_or_null("PistonRod") if p_vis != null else null,
			"base_rod_y": cell_size * 0.22,
			"extend_code": OS.find_keycode_from_string(str(pset.get("extend_key", "E"))),
			"retract_code": OS.find_keycode_from_string(str(pset.get("retract_key", "Q"))),
			"speed": float(specs["speed"]), "stroke": stroke_m, "force": float(specs["force"]), "target_ext": 0.0,
		})
		p_idx += 1
	return actuators

static func _create_mount_body(root_n: Node3D, bname: String, pos: Vector3, direction: int, radius: float, disabled_col: bool) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.name = bname
	b.position = pos
	b.mass = 4.0
	b.can_sleep = false
	PartMeshFactory._apply_direction_orientation(b, direction)
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = radius
	col.shape = sph
	col.disabled = disabled_col
	b.add_child(col)
	root_n.add_child(b)
	return b

static func _attach_subbody_parts(
	vehicle_root: Node3D, chassis: RigidBody3D, mount_tip: RigidBody3D, pc: PartConfig, sub_list: Array,
	p_idx: int, is_linked: bool, centroid: Vector3, world_pos: Vector3, cell_size: float,
	micro_cell_size: float, pmat: PhysicsMaterial, input_bus: InputSystem.InputBus,
	part_body_map: Dictionary, wheel_bodies: Array[RigidBody3D], steer_joints: Array[HingeJoint3D],
	traction_joints: Array[HingeJoint3D], wheel_brake_torques: Array[float], secondary_bodies: Array[RigidBody3D]
) -> void:
	var sub_wheels: Array[PartConfig] = []
	var inv_tip_basis: Basis = mount_tip.basis.inverse()
	for sc_raw in sub_list:
		var sc := sc_raw as PartConfig
		if sc == null: continue
		if PartData.is_wheel(sc.part_type):
			sub_wheels.append(sc)
			continue
		var rel_local: Vector3 = inv_tip_basis * (Vector3(sc.position - pc.position) * micro_cell_size)
		var scol := CollisionShape3D.new()
		var sbox := BoxShape3D.new()
		sbox.size = Vector3.ONE * cell_size * 0.92
		scol.shape = sbox
		scol.position = rel_local
		mount_tip.add_child(scol)
		var svis := PartMeshFactory.create_visual_node(sc, cell_size)
		svis.position = rel_local
		svis.basis = inv_tip_basis * svis.basis
		mount_tip.add_child(svis)
		mount_tip.mass += PartData.get_props(sc.part_type).mass
		part_body_map[sc.position] = { "body": mount_tip, "local_pos": rel_local }

	if sub_wheels.is_empty(): return
	var min_z: float = INF
	var max_z: float = -INF
	for sw in sub_wheels:
		var slz: float = (float(sw.position.z) - centroid.z) * micro_cell_size
		min_z = minf(min_z, slz)
		max_z = maxf(max_z, slz)
	for sw_i in sub_wheels.size():
		var sw := sub_wheels[sw_i]
		var sw_lp: Vector3 = (Vector3(sw.position) - centroid) * micro_cell_size
		var sw_wpos: Vector3 = world_pos + sw_lp
		var is_front: bool = input_bus.has_wire_for_port(sw.position, "steer") if input_bus != null else ((sw_lp.z <= (min_z + max_z) * 0.5) or (absf(max_z - min_z) < 0.1))
		var suffix := "%d_%d" % [p_idx, sw_i]
		var sw_b := SpawnerWheelRigBuilder.create_wheel_body(vehicle_root, sw, "PistonWheel_" + suffix, sw_wpos, 20.0, pmat, cell_size)
		wheel_bodies.append(sw_b)
		chassis.add_collision_exception_with(sw_b)
		sw_b.add_collision_exception_with(chassis)
		mount_tip.add_collision_exception_with(sw_b)
		sw_b.add_collision_exception_with(mount_tip)
		secondary_bodies.append(sw_b)
		var jres := SpawnerWheelRigBuilder.attach_wheel_joints(vehicle_root, mount_tip, sw_b, sw, sw_wpos, is_front, sw_lp.x < 0.0, cell_size, "Piston", suffix, 10.0)
		if is_linked:
			if jres["steer_joint"] != null: steer_joints.append(jres["steer_joint"])
			traction_joints.append(jres["traction_joint"])
			wheel_brake_torques.append(0.0)

static func create_piston_rot_joint(root_node: Node3D, body_a: RigidBody3D, body_b: RigidBody3D, pos: Vector3, base_basis: Basis, jtype: String, axis_str: String, angle_deg: float, jname: String) -> void:
	var lim_rad: float = deg_to_rad(clampf(angle_deg, 5.0, 180.0))
	if jtype == "hinge":
		var hj := HingeJoint3D.new()
		hj.name = jname
		hj.position = pos
		hj.basis = base_basis * (Basis(Vector3.UP, deg_to_rad(90.0)) if axis_str == "X" else Basis.IDENTITY)
		root_node.add_child(hj)
		hj.node_a = NodePath("../" + body_a.name)
		hj.node_b = NodePath("../" + body_b.name)
		hj.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
		hj.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -lim_rad)
		hj.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, lim_rad)
	elif jtype == "conetwist":
		var cj := ConeTwistJoint3D.new()
		cj.name = jname
		cj.position = pos
		cj.basis = base_basis * Basis(Vector3.FORWARD, deg_to_rad(-90.0))
		root_node.add_child(cj)
		cj.node_a = NodePath("../" + body_a.name)
		cj.node_b = NodePath("../" + body_b.name)
		cj.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, lim_rad)
		cj.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(10.0))
