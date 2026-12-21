## spawner_secondary_island.gd
## Generación de islas físicas secundarias (ruedas sueltas, engranajes, remolques)
## reutilizando SpawnerFactoryBuilder y SpawnerWheelRigBuilder.

class_name SpawnerSecondaryIsland
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const InputSystem = preload("res://core/input_system.gd")
const SpawnerFactoryBuilder = preload("res://driving/spawner/spawner_factory_builder.gd")
const SpawnerWheelRigBuilder = preload("res://driving/spawner/spawner_wheel_rig_builder.gd")

static func spawn_island(
	vehicle_root: Node3D,
	chassis: RigidBody3D,
	configs: Array,
	island_idx: int,
	spawn_pos: Vector3,
	primary_centroid: Vector3,
	centroid: Vector3,
	cell_size: float,
	micro_cell_size: float,
	is_data_linked: bool,
	input_bus: InputSystem.InputBus,
	part_body_map: Dictionary,
	secondary_bodies: Array[RigidBody3D]
) -> Dictionary:
	var created_joints: Array[HingeJoint3D] = []
	var created_steer_joints: Array[HingeJoint3D] = []
	if configs.is_empty():
		return { "traction_joints": created_joints, "steer_joints": created_steer_joints }

	var wheels: Array[PartConfig] = []
	var structure: Array[PartConfig] = []
	for raw in configs:
		var c := raw as PartConfig
		if PartData.is_wheel(c.part_type): wheels.append(c)
		else: structure.append(c)

	var wheel_r: float = PartData.get_wheel_radius(wheels[0].part_type, wheels[0].length_in_voxels) if not wheels.is_empty() else (cell_size * 0.5)
	var world_pos := Vector3(spawn_pos.x, spawn_pos.y + wheel_r + 0.15, spawn_pos.z)
	var island_world_pos: Vector3 = world_pos + (centroid - primary_centroid) * micro_cell_size

	var pmat := PhysicsMaterial.new()
	pmat.friction = 1.1
	pmat.rough = true
	pmat.bounce = 0.05

	# Caso 1: solo ruedas sueltas
	if structure.is_empty() and not wheels.is_empty():
		for i in wheels.size():
			var w := wheels[i]
			var bname: String = "Island_%d" % island_idx if wheels.size() == 1 else ("IslandWheel_%d_%d" % [island_idx, i])
			var body := SpawnerWheelRigBuilder.create_wheel_body(vehicle_root, w, bname, island_world_pos + (Vector3(w.position) - centroid) * micro_cell_size, 16.0, pmat, cell_size)
			body.linear_damp = 0.2
			body.angular_damp = 1.5
			_register_exceptions(body, chassis, secondary_bodies)
		return { "traction_joints": created_joints, "steer_joints": created_steer_joints }

	# Caso 2: estructura (+ ruedas opcionales)
	var body := RigidBody3D.new()
	body.name = "Island_%d" % island_idx
	body.position = island_world_pos
	body.can_sleep = false
	body.linear_damp = 0.2
	body.angular_damp = 2.0

	var total_m: float = 0.0
	var is_only_gear: bool = true
	for raw in structure:
		var pt: int = (raw as PartConfig).part_type
		total_m += PartData.get_mass(pt)
		if not PartData.is_gear(pt): is_only_gear = false
	body.mass = maxf(1.5 if is_only_gear else 15.0, total_m)
	vehicle_root.add_child(body)
	_register_exceptions(body, chassis, secondary_bodies)

	for raw in structure:
		var c := raw as PartConfig
		var lp: Vector3 = (Vector3(c.position) - centroid) * micro_cell_size
		if PartData.is_furnace(c.part_type) or PartData.is_press(c.part_type):
			SpawnerFactoryBuilder.add_tunnel_machine_colliders(body, lp, cell_size, c.direction, c.rotation)
		else:
			var col := CollisionShape3D.new()
			if PartData.is_axle(c.part_type):
				var cyl := CylinderShape3D.new()
				cyl.radius = micro_cell_size * 0.45
				cyl.height = float(c.length_in_voxels if c.length_in_voxels > 0 else 3) * micro_cell_size * 0.95
				col.shape = cyl
				col.rotation = _cylinder_rotation_for_dir(c.direction)
			elif PartData.is_gear(c.part_type):
				var cyl := CylinderShape3D.new()
				cyl.radius = maxf(micro_cell_size, float(PartData.get_gear_radius(c.part_type)) * (cell_size * 0.5))
				cyl.height = cell_size * 0.22
				col.shape = cyl
				col.rotation = _cylinder_rotation_for_dir(c.direction)
			else:
				var box := BoxShape3D.new()
				box.size = Vector3.ONE * cell_size * 0.92
				col.shape = box
			col.position = lp
			body.add_child(col)

		var visual := PartMeshFactory.create_visual_node(c, cell_size)
		visual.position = lp
		part_body_map[c.position] = { "body": body, "local_pos": lp }
		body.add_child(visual)
		SpawnerFactoryBuilder.attach_factory_controller(body, c, lp, visual, cell_size)

	var min_z: float = INF
	var max_z: float = -INF
	for w in wheels:
		var lz: float = (float(w.position.z) - centroid.z) * micro_cell_size
		min_z = minf(min_z, lz)
		max_z = maxf(max_z, lz)

	for i in wheels.size():
		var w := wheels[i]
		var lp: Vector3 = (Vector3(w.position) - centroid) * micro_cell_size
		var wheel_world_pos: Vector3 = island_world_pos + lp
		var is_front: bool = (input_bus != null and input_bus.has_wire_for_port(w.position, "steer")) or (is_data_linked and ((lp.z <= (min_z + max_z) * 0.5) or (absf(max_z - min_z) < 0.1)))
		var suffix := "%d_%d" % [island_idx, i]
		var wb := SpawnerWheelRigBuilder.create_wheel_body(vehicle_root, w, "SecWheel_" + suffix, wheel_world_pos, 16.0, pmat, cell_size)
		body.add_collision_exception_with(wb)
		wb.add_collision_exception_with(body)
		_register_exceptions(wb, chassis, secondary_bodies)
		var jres := SpawnerWheelRigBuilder.attach_wheel_joints(vehicle_root, body, wb, w, wheel_world_pos, is_front, lp.x < 0.0, cell_size, "Sec", suffix, 10.0)
		if is_data_linked:
			if jres["steer_joint"] != null: created_steer_joints.append(jres["steer_joint"])
			created_joints.append(jres["traction_joint"])

	return { "traction_joints": created_joints, "steer_joints": created_steer_joints }

static func _register_exceptions(body: RigidBody3D, chassis: RigidBody3D, secondary_bodies: Array[RigidBody3D]) -> void:
	if chassis != null:
		chassis.add_collision_exception_with(body)
		body.add_collision_exception_with(chassis)
	for other in secondary_bodies:
		if is_instance_valid(other):
			other.add_collision_exception_with(body)
			body.add_collision_exception_with(other)
	secondary_bodies.append(body)

static func _cylinder_rotation_for_dir(direction: int) -> Vector3:
	match direction:
		0: return Vector3(deg_to_rad(90.0), 0.0, 0.0)
		2: return Vector3(deg_to_rad(-90.0), 0.0, 0.0)
		1: return Vector3(0.0, 0.0, deg_to_rad(-90.0))
		3: return Vector3(0.0, 0.0, deg_to_rad(90.0))
		5: return Vector3(deg_to_rad(180.0), 0.0, 0.0)
		_: return Vector3.ZERO
