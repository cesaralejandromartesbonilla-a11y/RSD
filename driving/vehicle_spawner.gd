## vehicle_spawner.gd
## Orquestador modular de generación de vehículos físicos a partir de VehicleGraph.
## Delega la construcción de detalle a módulos especializados en driving/spawner/:
##   • SpawnerFactoryBuilder     → colisionadores de túnel y controladores de factoría
##   • SpawnerWheelRigBuilder    → ruedas, suspensión 6DOF, manguetas y juntas de tracción
##   • SpawnerPistonBuilder      → actuadores de pistón y sub-cuerpos articulados
##   • SpawnerAttachmentsBuilder → animadores, frenos, combustible, cadenas, mangueras y audio
##   • SpawnerSecondaryIsland    → islas físicas independientes (remolques/piezas sueltas)

class_name VehicleSpawner
extends Node3D

const DriveControllerScript = preload("res://driving/drive_controller.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const PartData = preload("res://core/part_data.gd")
const InputSystem = preload("res://core/input_system.gd")
const AerodynamicsValidator = preload("res://core/validators/aerodynamics_validator.gd")
const PistonSubbodySolver = preload("res://core/piston_subbody_solver.gd")
const DataBridgeSolver = preload("res://core/data_bridge_solver.gd")
const SpawnerFactoryBuilder = preload("res://driving/spawner/spawner_factory_builder.gd")
const SpawnerWheelRigBuilder = preload("res://driving/spawner/spawner_wheel_rig_builder.gd")
const SpawnerPistonBuilder = preload("res://driving/spawner/spawner_piston_builder.gd")
const SpawnerAttachmentsBuilder = preload("res://driving/spawner/spawner_attachments_builder.gd")
const SpawnerSecondaryIsland = preload("res://driving/spawner/spawner_secondary_island.gd")
const SpawnerArcadeBuilder = preload("res://driving/spawner/spawner_arcade_builder.gd")
const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

@export var cell_size: float = PartData.CELL_SIZE
@export var micro_cell_size: float = PartData.MICRO_CELL_SIZE
@export_enum("sim", "arcade") var physics_mode: String = "sim"

var grid_cell_size: float:
	get: return cell_size

var vehicle_root: Node3D = null
var chassis: RigidBody3D = null
var drive_controller: Node = null
var _secondary_bodies: Array[RigidBody3D] = []
var _part_body_map: Dictionary = {} # Vector3i -> { "body": RigidBody3D, "local_pos": Vector3 }

signal vehicle_spawned()
signal vehicle_destroyed()

# ─── API pública ───────────────────────────────────────────────────────────────
func spawn_from_graph(graph: Node, spawn_pos: Vector3 = Vector3.ZERO) -> bool:
	if vehicle_root != null:
		despawn()

	var islands: Array = []
	if graph.has_method("get_connected_components"):
		islands = graph.call("get_connected_components")
	else:
		var all_c: Array = graph.get_all_configs()
		if not all_c.is_empty():
			islands = [all_c]

	if islands.is_empty():
		push_warning("VehicleSpawner: grafo vacío.")
		return false

	vehicle_root = Node3D.new()
	vehicle_root.name = "VehicleRoot"
	add_child(vehicle_root)
	_secondary_bodies.clear()
	_part_body_map.clear()

	# 1. Isla Principal
	var primary_configs: Array = islands[0]
	var primary_centroid := _calculate_centroid(primary_configs)
	var input_bus := _resolve_input_bus(graph, primary_configs)
	_spawn_primary_vehicle(primary_configs, spawn_pos, primary_centroid, input_bus, graph)

	# 2. Islas Secundarias
	var hose_list: Array = graph.hose_links if (graph != null and "hose_links" in graph) else []
	var linked_islands: Array[int] = DataBridgeSolver.get_data_linked_island_indices(islands, hose_list)
	var relay_joints: Array[HingeJoint3D] = []
	var relay_steer_joints: Array[HingeJoint3D] = []

	for idx in range(1, islands.size()):
		var sec_configs: Array = islands[idx]
		var sec_res := SpawnerSecondaryIsland.spawn_island(
			vehicle_root, chassis, sec_configs, idx, spawn_pos, primary_centroid,
			_calculate_centroid(sec_configs), cell_size, micro_cell_size,
			linked_islands.has(idx), input_bus, _part_body_map, _secondary_bodies
		)
		relay_joints.append_array(sec_res.get("traction_joints", []))
		relay_steer_joints.append_array(sec_res.get("steer_joints", []))

	if not relay_joints.is_empty() and drive_controller != null and drive_controller.has_method("set_relay_traction_joints"):
		drive_controller.set_relay_traction_joints(relay_joints)
	if not relay_steer_joints.is_empty() and drive_controller != null and drive_controller.has_method("set_relay_steer_joints"):
		drive_controller.set_relay_steer_joints(relay_steer_joints)

	# 3. Mangueras DATA_BUS dinámicas entre islas/cuerpos reales
	var dynamic_hoses := SpawnerAttachmentsBuilder.build_dynamic_data_hoses(
		vehicle_root, hose_list, _part_body_map, spawn_pos, primary_centroid, cell_size, micro_cell_size
	)
	if not dynamic_hoses.is_empty() and drive_controller != null and drive_controller.has_method("set_dynamic_hoses"):
		drive_controller.set_dynamic_hoses(dynamic_hoses)

	vehicle_spawned.emit()
	return true

func despawn() -> void:
	if vehicle_root != null:
		vehicle_root.queue_free()
		vehicle_root = null
		chassis = null
		drive_controller = null
	vehicle_destroyed.emit()

func _calculate_centroid(configs: Array) -> Vector3:
	var c := Vector3.ZERO
	if configs.is_empty():
		return c
	for raw in configs:
		c += Vector3((raw as PartConfig).position)
	return c / float(configs.size())

func _resolve_input_bus(graph: Node, primary_configs: Array) -> InputSystem.InputBus:
	var input_bus: InputSystem.InputBus = graph.call("get_input_bus") if (graph != null and graph.has_method("get_input_bus")) else null
	if input_bus == null:
		input_bus = InputSystem.InputBus.new()
	if not input_bus.is_customized and input_bus.wires.is_empty():
		var typed_primary: Array[PartConfig] = []
		for raw in primary_configs:
			typed_primary.append(raw as PartConfig)
		input_bus.generate_default_wires(typed_primary)
	return input_bus

# ─── Generación de la Isla Principal ──────────────────────────────────────────
func _spawn_primary_vehicle(configs: Array, spawn_pos: Vector3, centroid: Vector3, input_bus: InputSystem.InputBus = null, graph: Node = null) -> void:
	var part_split: Dictionary = PistonSubbodySolver.partition_piston_subbodies(configs, graph)
	var main_configs: Array = part_split.get("main_configs", configs)
	var piston_subbodies: Dictionary = part_split.get("piston_bodies", {})

	var wheels: Array[PartConfig] = []
	var structure: Array[PartConfig] = []
	for raw in main_configs:
		var c := raw as PartConfig
		if PartData.is_wheel(c.part_type):
			wheels.append(c)
		else:
			structure.append(c)

	var wheel_r: float = PartData.get_wheel_radius(wheels[0].part_type, wheels[0].length_in_voxels) if not wheels.is_empty() else (cell_size * 0.5)
	var world_pos := Vector3(spawn_pos.x, spawn_pos.y + wheel_r + 0.15, spawn_pos.z)

	# Chasis principal
	chassis = RigidBody3D.new()
	chassis.name = "Chassis"
	chassis.position = world_pos
	chassis.can_sleep = false
	chassis.linear_damp = 0.15
	chassis.angular_damp = 2.5
	var struct_mass: float = 0.0
	for raw in structure:
		struct_mass += PartData.get_mass((raw as PartConfig).part_type)
	chassis.mass = maxf(40.0, struct_mass)
	chassis.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	chassis.center_of_mass = Vector3(0.0, -0.2, 0.0)
	vehicle_root.add_child(chassis)

	var gear_rotators := _build_primary_structure(structure, centroid)

	var eff_mode: String = physics_mode
	if graph != null and "physics_mode" in graph and str(graph.get("physics_mode")) != "":
		eff_mode = str(graph.get("physics_mode"))
	if eff_mode == "arcade":
		drive_controller = SpawnerArcadeBuilder.build_arcade_vehicle(
			chassis, vehicle_root, configs, wheels, structure, gear_rotators,
			centroid, cell_size, micro_cell_size, input_bus, graph
		)
		return

	# Ruedas, suspensión y dirección
	var steer_joints: Array[HingeJoint3D] = []
	var traction_joints: Array[HingeJoint3D] = []
	var wheel_bodies: Array[RigidBody3D] = []
	var pmat := PhysicsMaterial.new()
	pmat.friction = 1.2
	pmat.rough = true
	pmat.bounce = 0.05

	var min_z: float = INF
	var max_z: float = -INF
	for w in wheels:
		var lz: float = (float(w.position.z) - centroid.z) * micro_cell_size
		min_z = minf(min_z, lz)
		max_z = maxf(max_z, lz)

	for i in wheels.size():
		var w := wheels[i]
		var lp: Vector3 = (Vector3(w.position) - centroid) * micro_cell_size
		var wheel_world_pos: Vector3 = world_pos + lp
		var is_front: bool = input_bus.has_wire_for_port(w.position, "steer") if input_bus != null else ((lp.z <= (min_z + max_z) * 0.5) or (absf(max_z - min_z) < 0.1))

		var wb := SpawnerWheelRigBuilder.create_wheel_body(vehicle_root, w, "Wheel_" + str(i), wheel_world_pos, 25.0, pmat, cell_size)
		wheel_bodies.append(wb)
		chassis.add_collision_exception_with(wb)
		wb.add_collision_exception_with(chassis)

		var mount_body: RigidBody3D = chassis
		for sc_raw in configs:
			var sc := sc_raw as PartConfig
			if sc != null and PartData.is_suspension(sc.part_type) and Vector3(sc.position - w.position).length() <= 3.5:
				mount_body = SpawnerWheelRigBuilder.attach_suspension_hub(vehicle_root, chassis, wb, wheel_world_pos, i, sc, lp.y, graph)
				break

		var jres := SpawnerWheelRigBuilder.attach_wheel_joints(vehicle_root, mount_body, wb, w, wheel_world_pos, is_front, lp.x < 0.0, cell_size, "", str(i), 12.0, chassis)
		if jres["steer_joint"] != null:
			steer_joints.append(jres["steer_joint"])
		traction_joints.append(jres["traction_joint"])

	# Tren motriz y DriveController
	var typed_configs: Array[PartConfig] = []
	for raw in configs:
		typed_configs.append(raw as PartConfig)
	var chain_pairs: Array = graph.chain_links if (graph != null and "chain_links" in graph) else []
	var powertrain_res: PowertrainSolver.PowertrainResult = PowertrainSolver.solve(typed_configs, wheels, chain_pairs)
	var has_engine: bool = powertrain_res.has_engine
	var has_wheels: bool = not wheels.is_empty()

	var active_rotators: Array[Dictionary] = []
	for entry in gear_rotators:
		var cfg: PartConfig = entry["config"]
		active_rotators.append({ "node": entry["node"], "speed_mult": powertrain_res.gear_speeds.get(cfg, 0.0), "config": cfg, "visual": entry.get("visual") })

	var ctrl := DriveControllerScript.new()
	ctrl.name = "DriveController"
	vehicle_root.add_child(ctrl)
	drive_controller = ctrl
	ctrl.setup(chassis, steer_joints, traction_joints, wheel_bodies, powertrain_res, active_rotators, has_engine, has_wheels, input_bus)

	# Animadores, frenos, combustible, pistones, cadenas, mangueras y audio
	var piston_animators := SpawnerAttachmentsBuilder.bind_piston_animators(chassis, powertrain_res, cell_size)
	if not piston_animators.is_empty() and ctrl.has_method("set_piston_animators"):
		ctrl.set_piston_animators(piston_animators)

	var susp_animators := SpawnerAttachmentsBuilder.bind_suspension_animators(chassis, wheel_bodies, world_pos, powertrain_res)
	if not susp_animators.is_empty() and ctrl.has_method("set_suspension_animators"):
		ctrl.set_suspension_animators(susp_animators)

	var wheel_brake_torques := SpawnerAttachmentsBuilder.compute_wheel_brake_torques(typed_configs, wheels, input_bus)
	if ctrl.has_method("set_wheel_brake_torques"):
		ctrl.set_wheel_brake_torques(wheel_brake_torques)

	var hose_list_prim: Array = graph.hose_links if (graph != null and "hose_links" in graph) else []
	var fuel_info := SpawnerAttachmentsBuilder.resolve_fuel_system(typed_configs, hose_list_prim, powertrain_res, graph)
	if ctrl.has_method("set_fuel_system"):
		ctrl.set_fuel_system(fuel_info["enabled"], fuel_info["clusters"], fuel_info["has_combustion"])

	var piston_actuators := SpawnerPistonBuilder.build_piston_actuators(
		vehicle_root, chassis, configs, main_configs, piston_subbodies, hose_list_prim,
		centroid, world_pos, cell_size, micro_cell_size, pmat, input_bus, graph,
		_part_body_map, wheel_bodies, steer_joints, traction_joints, wheel_brake_torques, _secondary_bodies
	)
	if not piston_actuators.is_empty() and ctrl.has_method("set_piston_actuators"):
		ctrl.set_piston_actuators(piston_actuators)

	var chain_visuals := SpawnerAttachmentsBuilder.build_chain_and_track_visuals(chassis, ctrl, typed_configs, wheels, powertrain_res, centroid, micro_cell_size, graph)
	if not chain_visuals.is_empty() and ctrl.has_method("set_chain_visuals"):
		ctrl.set_chain_visuals(chain_visuals)
	SpawnerAttachmentsBuilder.build_static_hoses(chassis, hose_list_prim, centroid, cell_size, micro_cell_size)

	if has_engine:
		SpawnerAttachmentsBuilder.setup_engine_audio(chassis, ctrl, powertrain_res)

	var aero_val := AerodynamicsValidator.new()
	aero_val.validate(graph)
	ctrl.fluid_stats = aero_val.fluid_stats

	chassis.set_meta("engine_force", powertrain_res.total_torque)
	chassis.set_meta("has_motor", has_engine)
	chassis.set_meta("has_wheels", has_wheels)
	chassis.set_meta("gear_ratio", powertrain_res.total_ratio)

	# ── Bloques de fuerza (PartTypes 380..399) ─────────────────────────────
	# Histórico: este hook sólo existía en SpawnerArcadeBuilder, así que en
	# Simulación (el modo por defecto) instalar un jet/hover/ala no tenía
	# ningún efecto. La infraestructura de Wave 0 es agnóstica al backend:
	# BlockRegistry devuelve [] cuando ningún track registró providers, y
	# DriveController procesa `block_providers` en su `_physics_process`
	# independientemente de si hay backend Arcade o articulaciones 6DOF.
	# Por eso el mismo patrón se replica ahora en ambos caminos.
	# Con un vehículo sin piezas nuevas `force_providers` es vacío y este
	# bloque es un no-op exacto: no altera masa, joints ni telemetría.
	var force_providers: Array = BlockRegistry.build_for(
		typed_configs, chassis, centroid, micro_cell_size, input_bus
	)
	if not force_providers.is_empty():
		BlockRegistry.setup_all(force_providers, {
			"cell_size": cell_size,
			"micro_cell_size": micro_cell_size,
			"centroid": centroid,
			"powertrain_result": powertrain_res,
			"graph": graph,
			"vehicle_root": vehicle_root,
		})
		ctrl.set_block_providers(force_providers)

func _build_primary_structure(structure: Array[PartConfig], centroid: Vector3) -> Array[Dictionary]:
	var gear_rotators: Array[Dictionary] = []
	for c in structure:
		var lp: Vector3 = (Vector3(c.position) - centroid) * micro_cell_size
		if PartData.is_furnace(c.part_type) or PartData.is_press(c.part_type):
			SpawnerFactoryBuilder.add_tunnel_machine_colliders(chassis, lp, cell_size, c.direction, c.rotation)
		else:
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			var lp_offset := Vector3.ZERO
			if PartData.is_axle(c.part_type):
				var axle_len: float = float(c.length_in_voxels if c.length_in_voxels > 0 else 3) * micro_cell_size
				box.size = Vector3(axle_len, micro_cell_size * 0.85, micro_cell_size * 0.85)
			elif PartData.is_aero_surface(c.part_type):
				var s: float = micro_cell_size
				match c.part_type:
					351: box.size = Vector3(s * 0.95, s * 0.25, s * 1.95)
					352: box.size = Vector3(s * 1.95, s * 0.25, s * 1.95)
					_:   box.size = Vector3(s * 0.95, s * 0.25, s * 0.95)
				PartMeshFactory._apply_part_basis(col, c.direction, c.rotation)
			elif PartData.is_conveyor(c.part_type):
				box.size = Vector3(cell_size * 0.90, cell_size * 0.30, cell_size * 0.95)
				PartMeshFactory._apply_part_basis(col, c.direction, c.rotation)
				lp_offset = col.basis * Vector3(0.0, -cell_size * 0.20, 0.0)
			else:
				box.size = Vector3.ONE * cell_size * 0.92
			col.shape = box
			col.position = lp + lp_offset
			chassis.add_child(col)

		var visual := PartMeshFactory.create_visual_node(c, cell_size)
		visual.position = lp
		_part_body_map[c.position] = { "body": chassis, "local_pos": lp }
		chassis.add_child(visual)

		if visual.has_node("Rotator"):
			gear_rotators.append({ "node": visual.get_node("Rotator"), "config": c, "visual": visual })
		if visual.has_node("Piston"):
			visual.get_node("Piston").set_meta("part_config", c)
		if PartData.is_suspension(c.part_type) or PartData.get_props(c.part_type).force_output > 0.0:
			visual.set_meta("part_config", c)
		SpawnerFactoryBuilder.attach_factory_controller(chassis, c, lp, visual, cell_size)

	if structure.is_empty():
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(cell_size, 0.2, cell_size)
		col.shape = box
		chassis.add_child(col)
	return gear_rotators

static func _add_tunnel_machine_colliders(parent: Node3D, lp: Vector3, p_cell_size: float, direction: int, rotation: int) -> void:
	SpawnerFactoryBuilder.add_tunnel_machine_colliders(parent, lp, p_cell_size, direction, rotation)
