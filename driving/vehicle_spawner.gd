## vehicle_spawner.gd
## Genera un vehículo físico articulado a partir de VehicleGraph.
##
## Características:
##   • Sistema multi-isla: genera la isla principal conducible y las islas separadas
##     como cuerpos físicos independientes con colisiones, gravedad y ruedas libres.
##   • Ruedas delanteras con mangueta rígida (Knuckle de 16kg) y HingeJoint3D estabilizado
##     con bias/relaxation para evitar holguras y permitir autoalineado preciso.
##   • Ruedas traseras motrices directas con tracción articular.
##   • Integración completa con DriveController (curvas de potencia y tracción).
##   • Totalmente adaptado a cuadrícula de micro-voxeles (posicionamiento por micro_cell_size).

class_name VehicleSpawner
extends Node3D

const DriveControllerScript = preload("res://driving/drive_controller.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const PartData = preload("res://core/part_data.gd")
const InputSystem = preload("res://core/input_system.gd")
const AerodynamicsValidator = preload("res://core/validators/aerodynamics_validator.gd")
const EngineAudioSynthScript = preload("res://audio/engine_audio_synth.gd")
const ChainMeshBuilder = preload("res://core/meshes/chain_mesh_builder.gd")
const HoseMeshBuilder = preload("res://core/meshes/hose_mesh_builder.gd")
const SuspensionMeshBuilder = preload("res://core/meshes/suspension_mesh_builder.gd")
const PistonSubbodySolver = preload("res://core/piston_subbody_solver.gd")
const DataBridgeSolver = preload("res://core/data_bridge_solver.gd")
const FluidTankSolver = preload("res://core/fluid_tank_solver.gd")
const HoseNetworkSolver = preload("res://core/hose_network_solver.gd")
const PartPortSpec = preload("res://core/part_port_spec.gd")
const BlockExtractorController = preload("res://factory/machines/block_extractor_controller.gd")
const BlockConveyorController = preload("res://factory/logistics/block_conveyor_controller.gd")
const BlockFurnaceController = preload("res://factory/machines/block_furnace_controller.gd")
const BlockPressController = preload("res://factory/machines/block_press_controller.gd")
const BlockSellZoneController = preload("res://factory/machines/block_sell_zone_controller.gd")
const BlockStorageHopperController = preload("res://factory/machines/block_storage_hopper_controller.gd")

@export var cell_size: float = PartData.CELL_SIZE
@export var micro_cell_size: float = PartData.MICRO_CELL_SIZE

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

	# Obtener componentes conexas (islas independientes)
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

	# Contenedor raíz para todos los cuerpos e islas generadas
	vehicle_root = Node3D.new()
	vehicle_root.name = "VehicleRoot"
	add_child(vehicle_root)
	_secondary_bodies.clear()
	_part_body_map.clear()

	# ── 1. Generar la Isla Principal (Vehículo Conducible) ───────────────────────
	var primary_configs: Array = islands[0]
	var primary_centroid := _calculate_centroid(primary_configs)

	var input_bus: InputSystem.InputBus = null
	if graph != null and graph.has_method("get_input_bus"):
		input_bus = graph.call("get_input_bus")
	if input_bus == null:
		input_bus = InputSystem.InputBus.new()
	if not input_bus.is_customized and input_bus.wires.is_empty():
		var typed_primary: Array[PartConfig] = []
		for raw in primary_configs:
			typed_primary.append(raw as PartConfig)
		input_bus.generate_default_wires(typed_primary)

	_spawn_primary_vehicle(primary_configs, spawn_pos, primary_centroid, input_bus, graph)

	var hose_list: Array = graph.hose_links if (graph != null and "hose_links" in graph) else []
	var linked_islands: Array[int] = DataBridgeSolver.get_data_linked_island_indices(islands, hose_list)
	var relay_joints: Array[HingeJoint3D] = []
	var relay_steer_joints: Array[HingeJoint3D] = []

	# ── 2. Generar Islas Secundarias (Cuerpos Físicos Separados) ─────────────────
	for idx in range(1, islands.size()):
		var sec_configs: Array = islands[idx]
		var is_data_linked: bool = linked_islands.has(idx)
		var sec_res: Dictionary = _spawn_secondary_island(sec_configs, idx, spawn_pos, primary_centroid, is_data_linked, input_bus)
		relay_joints.append_array(sec_res.get("traction_joints", []))
		relay_steer_joints.append_array(sec_res.get("steer_joints", []))

	if not relay_joints.is_empty() and drive_controller != null and drive_controller.has_method("set_relay_traction_joints"):
		drive_controller.set_relay_traction_joints(relay_joints)
	if not relay_steer_joints.is_empty() and drive_controller != null and drive_controller.has_method("set_relay_steer_joints"):
		drive_controller.set_relay_steer_joints(relay_steer_joints)

	# Dibujar mangueras DATA_BUS dinámicas vinculadas a los cuerpos reales
	var dynamic_hoses: Array[Dictionary] = []
	for h in hose_list:
		if not (h is Dictionary) or int(h.get("port_type", -1)) != PartPortSpec.PortType.DATA_BUS:
			continue
		var pa: Vector3i = h.get("a", Vector3i.ZERO)
		var pb: Vector3i = h.get("b", Vector3i.ZERO)
		var info_a: Dictionary = _part_body_map.get(pa, {})
		var info_b: Dictionary = _part_body_map.get(pb, {})
		var body_a := info_a.get("body") as RigidBody3D
		var body_b := info_b.get("body") as RigidBody3D
		var la: Vector3 = (info_a.get("local_pos", Vector3.ZERO) as Vector3) + Vector3(0.0, cell_size * 0.4, 0.0)
		var lb: Vector3 = (info_b.get("local_pos", Vector3.ZERO) as Vector3) + Vector3(0.0, cell_size * 0.4, 0.0)
		if body_a != null and body_a == body_b:
			var same_hose := HoseMeshBuilder.build_hose_visual(la, Vector3.UP, lb, Vector3.UP, PartPortSpec.PortType.DATA_BUS)
			same_hose.name = "DataBridgeHose"
			body_a.add_child(same_hose)
		elif body_a != null and body_b != null:
			var wa: Vector3 = body_a.position + body_a.basis * la
			var wb: Vector3 = body_b.position + body_b.basis * lb
			var db_hose := HoseMeshBuilder.build_hose_visual(wa, Vector3.UP, wb, Vector3.UP, PartPortSpec.PortType.DATA_BUS)
			db_hose.name = "DataBridgeHose"
			vehicle_root.add_child(db_hose)
			dynamic_hoses.append({
				"parent": vehicle_root,
				"node": db_hose,
				"body_a": body_a,
				"local_a": la,
				"body_b": body_b,
				"local_b": lb,
				"port_type": PartPortSpec.PortType.DATA_BUS,
				"last_a": wa,
				"last_b": wb,
			})
		else:
			var wa_fb: Vector3 = spawn_pos + (Vector3(pa) - primary_centroid) * micro_cell_size + Vector3(0.0, cell_size * 0.4, 0.0)
			var wb_fb: Vector3 = spawn_pos + (Vector3(pb) - primary_centroid) * micro_cell_size + Vector3(0.0, cell_size * 0.4, 0.0)
			var db_hose_fb := HoseMeshBuilder.build_hose_visual(wa_fb, Vector3.UP, wb_fb, Vector3.UP, PartPortSpec.PortType.DATA_BUS)
			db_hose_fb.name = "DataBridgeHose"
			vehicle_root.add_child(db_hose_fb)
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

# ─── Generación de la Isla Principal (Vehículo del Jugador) ───────────────────
func _spawn_primary_vehicle(configs: Array, spawn_pos: Vector3, centroid: Vector3, input_bus: InputSystem.InputBus = null, graph: Node = null) -> void:
	var part_split: Dictionary = PistonSubbodySolver.partition_piston_subbodies(configs, graph)
	var main_configs: Array = part_split.get("main_configs", configs)
	var piston_subbodies: Dictionary = part_split.get("piston_bodies", {})

	var wheels: Array[PartConfig] = []
	var motors: Array[PartConfig] = []
	var structure: Array[PartConfig] = []

	for raw in main_configs:
		var c := raw as PartConfig
		if PartData.is_wheel(c.part_type):
			wheels.append(c)
		elif PartData.is_motor(c.part_type):
			motors.append(c)
			structure.append(c)
		else:
			structure.append(c)

	var wheel_r: float = cell_size * 0.5
	if not wheels.is_empty():
		wheel_r = PartData.get_wheel_radius(wheels[0].part_type, wheels[0].length_in_voxels)
	var spawn_y: float = spawn_pos.y + wheel_r + 0.15
	var world_pos := Vector3(spawn_pos.x, spawn_y, spawn_pos.z)

	# Chasis Principal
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

	var gear_rotators: Array[Dictionary] = []

	for raw in structure:
		var c := raw as PartConfig
		var lp: Vector3 = (Vector3(c.position) - centroid) * micro_cell_size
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
			# Base de bastidor baja para permitir que los ítems viajen sobre la superficie
			box.size = Vector3(cell_size * 0.90, cell_size * 0.30, cell_size * 0.95)
			PartMeshFactory._apply_part_basis(col, c.direction, c.rotation)
			lp_offset = col.basis * Vector3(0.0, -cell_size * 0.20, 0.0)
		elif PartData.is_furnace(c.part_type) or PartData.is_press(c.part_type):
			# Túnel pasante libre de colisión central: colisionadores en techo, base y paredes laterales
			_add_tunnel_machine_colliders(chassis, lp, cell_size, c.direction, c.rotation)
		else:
			box.size = Vector3.ONE * cell_size * 0.92

		if not (PartData.is_furnace(c.part_type) or PartData.is_press(c.part_type)):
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
		if PartData.is_suspension(c.part_type):
			visual.set_meta("part_config", c)

		# Controladores funcionales de factoría en el chasis (orientados según la pieza)
		if PartData.is_extractor(c.part_type):
			var extractor_ctrl := BlockExtractorController.new()
			extractor_ctrl.name = "ExtractorCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			extractor_ctrl.position = lp
			PartMeshFactory._apply_part_basis(extractor_ctrl, c.direction, c.rotation)
			extractor_ctrl.visual_node = visual
			chassis.add_child(extractor_ctrl)
		elif PartData.is_conveyor(c.part_type):
			var conveyor_ctrl := BlockConveyorController.new()
			conveyor_ctrl.name = "ConveyorCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			conveyor_ctrl.position = lp
			PartMeshFactory._apply_part_basis(conveyor_ctrl, c.direction, c.rotation)
			conveyor_ctrl.visual_node = visual
			var a_col := CollisionShape3D.new()
			var a_box := BoxShape3D.new()
			a_box.size = Vector3(cell_size * 0.85, cell_size * 0.35, cell_size * 0.95)
			a_col.shape = a_box
			a_col.position = Vector3(0.0, cell_size * 0.18, 0.0)
			conveyor_ctrl.add_child(a_col)
			chassis.add_child(conveyor_ctrl)
		elif PartData.is_furnace(c.part_type):
			var furnace_ctrl := BlockFurnaceController.new()
			furnace_ctrl.name = "FurnaceCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			furnace_ctrl.position = lp
			PartMeshFactory._apply_part_basis(furnace_ctrl, c.direction, c.rotation)
			furnace_ctrl.setup(visual, cell_size)
			chassis.add_child(furnace_ctrl)
		elif PartData.is_press(c.part_type):
			var press_ctrl := BlockPressController.new()
			press_ctrl.name = "PressCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			press_ctrl.position = lp
			PartMeshFactory._apply_part_basis(press_ctrl, c.direction, c.rotation)
			press_ctrl.setup(visual, cell_size)
			chassis.add_child(press_ctrl)
		elif PartData.is_sell_zone(c.part_type):
			var sell_ctrl := BlockSellZoneController.new()
			sell_ctrl.name = "SellZoneCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			sell_ctrl.position = lp
			PartMeshFactory._apply_part_basis(sell_ctrl, c.direction, c.rotation)
			sell_ctrl.setup(visual, cell_size)
			chassis.add_child(sell_ctrl)
		elif PartData.is_storage_hopper(c.part_type):
			var hopper_ctrl := BlockStorageHopperController.new()
			hopper_ctrl.name = "HopperCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			hopper_ctrl.position = lp
			PartMeshFactory._apply_part_basis(hopper_ctrl, c.direction, c.rotation)
			hopper_ctrl.setup(visual, cell_size)
			chassis.add_child(hopper_ctrl)

	if structure.is_empty():
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var lp_offset := Vector3.ZERO
		box.size = Vector3(cell_size, 0.2, cell_size)
		col.shape = box
		chassis.add_child(col)

	# Clasificación de ruedas
	var steer_joints: Array[HingeJoint3D] = []
	var traction_joints: Array[HingeJoint3D] = []
	var wheel_bodies: Array[RigidBody3D] = []

	var min_z: float = INF
	var max_z: float = -INF
	for w in wheels:
		var lz: float = (float(w.position.z) - centroid.z) * micro_cell_size
		if lz < min_z: min_z = lz
		if lz > max_z: max_z = lz

	var pmat := PhysicsMaterial.new()
	pmat.friction = 1.2
	pmat.rough = true
	pmat.bounce = 0.05

	for i in wheels.size():
		var w := wheels[i]
		var lp: Vector3 = (Vector3(w.position) - centroid) * micro_cell_size
		var wheel_world_pos: Vector3 = world_pos + lp

		var is_front: bool = false
		if input_bus != null:
			is_front = input_bus.has_wire_for_port(w.position, "steer")
		else:
			is_front = (lp.z <= (min_z + max_z) * 0.5) or (absf(max_z - min_z) < 0.1)
		var is_left: bool = (lp.x < 0.0)

		var wb := RigidBody3D.new()
		wb.name = "Wheel_" + str(i)
		wb.position = wheel_world_pos
		wb.mass = 25.0
		wb.can_sleep = false
		wb.physics_material_override = pmat.duplicate()
		var tire_compound: String = PartData.get_wheel_compound(w.part_type)
		wb.set_meta("tire_compound", tire_compound)

		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		var this_wheel_r: float = PartData.get_wheel_radius(w.part_type, w.length_in_voxels)
		cyl.radius = this_wheel_r
		cyl.height = cell_size * 0.38
		col.shape = cyl
		col.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		wb.add_child(col)

		_add_wheel_visual(wb, this_wheel_r, tire_compound)
		vehicle_root.add_child(wb)
		wheel_bodies.append(wb)

		chassis.add_collision_exception_with(wb)
		wb.add_collision_exception_with(chassis)

		# Detectar si esta rueda está montada sobre una pieza de suspensión (para recorrido vertical Y real)
		var linked_susp: PartConfig = null
		for sc_raw in configs:
			var sc := sc_raw as PartConfig
			if sc != null and PartData.is_suspension(sc.part_type):
				if Vector3(sc.position - w.position).length() <= 3.5:
					linked_susp = sc
					break

		var mount_body: RigidBody3D = chassis
		if linked_susp != null:
			var hub := RigidBody3D.new()
			hub.name = "SuspHub_" + str(i)
			hub.position = wheel_world_pos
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
			sj.name = "SuspSpring_" + str(i)
			sj.position = wheel_world_pos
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
			mount_body = hub
			wb.set_meta("linked_susp_pos", linked_susp.position)
			wb.set_meta("rest_local_y", lp.y)

		if is_front:
			# Mangueta (Knuckle) ubicada hacia el interior (0.25 celdas hacia el centro)
			var offset_x: float = (0.25 * cell_size) if not is_left else (-0.25 * cell_size)
			var knuckle_pos := Vector3(wheel_world_pos.x - offset_x, wheel_world_pos.y, wheel_world_pos.z)

			var knuckle := RigidBody3D.new()
			knuckle.name = "Knuckle_" + str(i)
			knuckle.position = knuckle_pos
			knuckle.mass = 12.0
			knuckle.can_sleep = false

			# Colisión deshabilitada en la mangueta (articulación pura sin contacto con suelo)
			var k_col := CollisionShape3D.new()
			var k_sph := SphereShape3D.new()
			k_sph.radius = 0.1
			k_col.shape = k_sph
			k_col.disabled = true
			knuckle.add_child(k_col)

			vehicle_root.add_child(knuckle)

			chassis.add_collision_exception_with(knuckle)
			knuckle.add_collision_exception_with(chassis)
			wb.add_collision_exception_with(knuckle)
			knuckle.add_collision_exception_with(wb)

			# Joint de Dirección (Pivote vertical Y: Chasis -> Mangueta)
			var steer_j := HingeJoint3D.new()
			steer_j.name = "SteerJoint_" + str(i)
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
			steer_joints.append(steer_j)

			# Joint de Tracción/Rodadura (Eje lateral X: Mangueta -> Rueda)
			var trac_j := HingeJoint3D.new()
			trac_j.name = "TractionJoint_" + str(i)
			trac_j.position = knuckle_pos
			trac_j.transform.basis = Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0))
			vehicle_root.add_child(trac_j)

			trac_j.node_a = NodePath("../" + knuckle.name)
			trac_j.node_b = NodePath("../" + wb.name)
			traction_joints.append(trac_j)
		else:
			# Rueda Trasera Directa al Chasis
			var trac_j := HingeJoint3D.new()
			trac_j.name = "TractionJoint_" + str(i)
			trac_j.position = wheel_world_pos
			trac_j.transform.basis = Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0))
			vehicle_root.add_child(trac_j)

			trac_j.node_a = NodePath("../" + mount_body.name)
			trac_j.node_b = NodePath("../" + wb.name)
			traction_joints.append(trac_j)

	# Tren Motriz y Resolución de Engranajes
	var typed_configs: Array[PartConfig] = []
	for raw in configs:
		typed_configs.append(raw as PartConfig)

	var chain_pairs: Array = graph.chain_links if (graph != null and "chain_links" in graph) else []
	var powertrain_res: PowertrainSolver.PowertrainResult = PowertrainSolver.solve(typed_configs, wheels, chain_pairs)

	var has_engine: bool = powertrain_res.has_engine
	var has_wheels: bool = wheels.size() > 0

	# Mapear multiplicador de velocidad angular a cada rotator (0.0 por defecto si no está conectado)
	var active_rotators: Array[Dictionary] = []
	for entry in gear_rotators:
		var cfg: PartConfig = entry["config"]
		var speed_mult: float = powertrain_res.gear_speeds.get(cfg, 0.0)
		active_rotators.append({
			"node": entry["node"],
			"speed_mult": speed_mult,
			"config": cfg,
			"visual": entry.get("visual")
		})

	var ctrl := DriveControllerScript.new()
	ctrl.name = "DriveController"
	vehicle_root.add_child(ctrl)
	drive_controller = ctrl
	ctrl.setup(chassis, steer_joints, traction_joints, wheel_bodies, powertrain_res, active_rotators, has_engine, has_wheels, input_bus)

	# Vincular pistones animados de motores de combustión modulares (Fase M2)
	var piston_animators: Array[Dictionary] = []
	if not powertrain_res.modular_assemblies.is_empty():
		var phase_by_cyl: Dictionary = {}
		for asm in powertrain_res.modular_assemblies:
			for unit in asm.cylinders:
				phase_by_cyl[unit.cylinder] = unit.phase_offset_rad
		for child in chassis.get_children():
			if child.has_node("Piston"):
				var p_node: Node3D = child.get_node("Piston") as Node3D
				var cfg: PartConfig = p_node.get_meta("part_config", null) as PartConfig
				if cfg != null and phase_by_cyl.has(cfg):
					piston_animators.append({
						"node": p_node,
						"phase": float(phase_by_cyl[cfg]),
						"stroke": cell_size * 0.14,
					})
	if not piston_animators.is_empty() and ctrl.has_method("set_piston_animators"):
		ctrl.set_piston_animators(piston_animators)

	# Vincular animadores de suspensiones (4 brazos + cardán giratorio)
	var susp_animators: Array[Dictionary] = []
	var susp_vis_by_pos: Dictionary = {}
	for ch in chassis.get_children():
		if ch.has_meta("part_config"):
			var scfg := ch.get_meta("part_config") as PartConfig
			if scfg != null and PartData.is_suspension(scfg.part_type):
				susp_vis_by_pos[scfg.position] = { "vis": ch, "cfg": scfg }
	for wb in wheel_bodies:
		if wb.has_meta("linked_susp_pos"):
			var spos: Vector3i = wb.get_meta("linked_susp_pos")
			if susp_vis_by_pos.has(spos):
				var entry: Dictionary = susp_vis_by_pos[spos]
				var s_vis: Node3D = entry["vis"]
				var s_cfg: PartConfig = entry["cfg"]
				var w_local_in_susp: Vector3 = s_vis.transform.affine_inverse() * ((wb.position - world_pos))
				var outer_pos_z: bool = (w_local_in_susp.z >= 0.0)
				susp_animators.append({
					"vis": s_vis,
					"wheel": wb,
					"rest_y": float(wb.get_meta("rest_local_y", 0.0)),
					"outer_is_pos_z": outer_pos_z,
					"cardan": s_vis.get_node_or_null("CardanPivot/CardanRotator"),
					"speed_mult": float(powertrain_res.gear_speeds.get(s_cfg, 1.0)),
				})
	if not susp_animators.is_empty() and ctrl.has_method("set_suspension_animators"):
		ctrl.set_suspension_animators(susp_animators)

	# Frenos dedicados cableados (rueda o eje): calcular torque de frenado por rueda
	var wheel_brake_torques: Array[float] = []
	wheel_brake_torques.resize(wheels.size())
	wheel_brake_torques.fill(0.0)
	var wired_brakes: Array[PartConfig] = []
	for bc in typed_configs:
		if PartData.is_brake(bc.part_type):
			if input_bus == null or input_bus.has_wire_for_port(bc.position, "brake"):
				wired_brakes.append(bc)
	if not wired_brakes.is_empty():
		for wi in range(wheels.size()):
			var wcfg := wheels[wi]
			var brk_sum: float = 0.0
			for bc in wired_brakes:
				var on_wheel: bool = Vector3(bc.position - wcfg.position).length() <= 3.5
				var on_same_axle: bool = false
				if not on_wheel:
					for ax in typed_configs:
						if PartData.is_axle(ax.part_type):
							if PowertrainSolver._is_wheel_connected_to_driving_part(wcfg, ax) and PowertrainSolver._is_same_shaft(bc, ax):
								on_same_axle = true
								break
				if on_wheel or on_same_axle:
					brk_sum += PartData.get_brake_torque(bc.part_type)
			wheel_brake_torques[wi] = brk_sum
	if ctrl.has_method("set_wheel_brake_torques"):
		ctrl.set_wheel_brake_torques(wheel_brake_torques)

	var hose_list_prim: Array = graph.hose_links if (graph != null and "hose_links" in graph) else []

	# Sistema de Combustible (opcional desde ModeSwitchMenu + Tanque 375 en modo "fuel")
	var tank_clusters: Array = FluidTankSolver.solve_clusters(typed_configs, true, graph)
	var net_res := HoseNetworkSolver.solve(typed_configs, hose_list_prim)
	var cluster_by_pos: Dictionary = {}
	for cl in tank_clusters:
		for blk in cl.blocks:
			cluster_by_pos[blk.position] = cl
	var connected_fuel_clusters: Array = []
	for route in net_res.fluid_routes:
		if route.port_type != PartPortSpec.PortType.FLUID_FUEL:
			continue
		var ca = cluster_by_pos.get(route.from_config.position, null)
		var cb = cluster_by_pos.get(route.to_config.position, null)
		var fam_a: int = PartPortSpec.get_motor_family(route.from_config.part_type)
		var fam_b: int = PartPortSpec.get_motor_family(route.to_config.part_type)
		var eng_a: bool = (route.from_config.part_type in [370, 371, 372]) or (fam_a in [2, 3, 4])
		var eng_b: bool = (route.to_config.part_type in [370, 371, 372]) or (fam_b in [2, 3, 4])
		if ca != null and ca.fluid_type == "fuel" and eng_b and not connected_fuel_clusters.has(ca):
			connected_fuel_clusters.append(ca)
		elif cb != null and cb.fluid_type == "fuel" and eng_a and not connected_fuel_clusters.has(cb):
			connected_fuel_clusters.append(cb)
	var has_combustion: bool = (powertrain_res.dominant_motor_family in [2, 3, 4])
	if not has_combustion:
		for tc in typed_configs:
			if tc.part_type in [370, 371, 372, 373, 374] or (PartPortSpec.get_motor_family(tc.part_type) in [2, 3, 4]):
				has_combustion = true
				break
	var fuel_enabled: bool = bool(graph.get("fuel_consumption_enabled")) if (graph != null and "fuel_consumption_enabled" in graph) else false
	if ctrl.has_method("set_fuel_system"):
		ctrl.set_fuel_system(fuel_enabled, connected_fuel_clusters, has_combustion)

	# Actuadores Lineales de Pistón (92, 139, 140) con Generic6DOFJoint3D y teclas configuradas
	var subbody_groups: Array = [main_configs]
	var subbody_group_idx: Dictionary = {}
	for c_raw in configs:
		var pc_g := c_raw as PartConfig
		if pc_g != null and piston_subbodies.has(pc_g):
			subbody_group_idx[pc_g] = subbody_groups.size()
			subbody_groups.append(piston_subbodies[pc_g])
	var linked_subbodies: Array[int] = DataBridgeSolver.get_data_linked_island_indices(subbody_groups, hose_list_prim)

	var piston_actuators: Array[Dictionary] = []
	var p_idx: int = 0
	for c_raw in configs:
		var pc := c_raw as PartConfig
		if pc == null or not PartData.is_piston(pc.part_type):
			continue
		var lp_p: Vector3 = (Vector3(pc.position) - centroid) * micro_cell_size
		var p_world_pos: Vector3 = world_pos + lp_p
		var specs: Dictionary = PartData.get_piston_specs(pc.part_type)
		var pset: Dictionary = graph.call("get_part_settings", pc.position) if (graph != null and graph.has_method("get_part_settings")) else {}
		var ext_key: String = str(pset.get("extend_key", "E"))
		var ret_key: String = str(pset.get("retract_key", "Q"))
		var stroke_m: float = float(pset.get("stroke_m", specs["stroke"]))

		var base_jtype: String = str(pset.get("base_joint", "none"))
		var base_axis: String = str(pset.get("base_axis", "X"))
		var base_angle: float = float(pset.get("base_angle", 45.0 if base_jtype == "hinge" else 20.0))
		var tip_jtype: String = str(pset.get("tip_joint", "none"))
		var tip_axis: String = str(pset.get("tip_axis", "X"))
		var tip_angle: float = float(pset.get("tip_angle", 45.0 if tip_jtype == "hinge" else 20.0))

		var anchor_body: RigidBody3D = chassis
		var base_mount: RigidBody3D = null
		if base_jtype != "none":
			base_mount = RigidBody3D.new()
			base_mount.name = "PistonBaseMount_" + str(p_idx)
			base_mount.position = p_world_pos
			base_mount.mass = 4.0
			base_mount.can_sleep = false
			PartMeshFactory._apply_direction_orientation(base_mount, pc.direction)
			var bm_col := CollisionShape3D.new()
			var bm_sph := SphereShape3D.new()
			bm_sph.radius = 0.06
			bm_col.shape = bm_sph
			bm_col.disabled = true
			base_mount.add_child(bm_col)
			vehicle_root.add_child(base_mount)
			chassis.add_collision_exception_with(base_mount)
			base_mount.add_collision_exception_with(chassis)
			_create_piston_rot_joint(vehicle_root, chassis, base_mount, p_world_pos, base_mount.basis, base_jtype, base_axis, base_angle, "PistonBaseJoint_" + str(p_idx))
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
			var ptip := RigidBody3D.new()
			ptip.name = "PistonTip_" + str(p_idx)
			ptip.position = p_world_pos
			ptip.mass = 4.0
			ptip.can_sleep = false
			PartMeshFactory._apply_direction_orientation(ptip, pc.direction)
			var pt_col := CollisionShape3D.new()
			var pt_sph := SphereShape3D.new()
			pt_sph.radius = cell_size * 0.16
			pt_col.shape = pt_sph
			ptip.add_child(pt_col)
			vehicle_root.add_child(ptip)
			chassis.add_collision_exception_with(ptip)
			ptip.add_collision_exception_with(chassis)
			phead.add_collision_exception_with(ptip)
			ptip.add_collision_exception_with(phead)
			_create_piston_rot_joint(vehicle_root, phead, ptip, p_world_pos, phead.basis, tip_jtype, tip_axis, tip_angle, "PistonTipJoint_" + str(p_idx))
			mount_tip = ptip

		# Montar bloques del SubBody conectados a la punta del pistón sobre phead/ptip
		if piston_subbodies.has(pc):
			var is_sub_data_linked: bool = linked_subbodies.has(int(subbody_group_idx.get(pc, -1)))
			var sub_list: Array = piston_subbodies[pc]
			var sub_wheels: Array[PartConfig] = []
			var inv_tip_basis: Basis = mount_tip.basis.inverse()
			for sc_raw in sub_list:
				var sc := sc_raw as PartConfig
				if sc == null:
					continue
				if PartData.is_wheel(sc.part_type):
					sub_wheels.append(sc)
					continue
				var rel_world: Vector3 = Vector3(sc.position - pc.position) * micro_cell_size
				var rel_local: Vector3 = inv_tip_basis * rel_world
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
				_part_body_map[sc.position] = { "body": mount_tip, "local_pos": rel_local }

			if not sub_wheels.is_empty():
				var sub_min_z: float = INF
				var sub_max_z: float = -INF
				for sw in sub_wheels:
					var slz: float = (float(sw.position.z) - centroid.z) * micro_cell_size
					if slz < sub_min_z: sub_min_z = slz
					if slz > sub_max_z: sub_max_z = slz
				for sw_i in sub_wheels.size():
					var sw := sub_wheels[sw_i]
					var sw_lp: Vector3 = (Vector3(sw.position) - centroid) * micro_cell_size
					var sw_world_pos: Vector3 = world_pos + sw_lp
					var sw_is_front: bool = input_bus.has_wire_for_port(sw.position, "steer") if input_bus != null else ((sw_lp.z <= (sub_min_z + sub_max_z) * 0.5) or (absf(sub_max_z - sub_min_z) < 0.1))
					var sw_is_left: bool = (sw_lp.x < 0.0)
					var sw_b := RigidBody3D.new()
					sw_b.name = "PistonWheel_%d_%d" % [p_idx, sw_i]
					sw_b.position = sw_world_pos
					sw_b.mass = 20.0
					sw_b.can_sleep = false
					sw_b.physics_material_override = pmat.duplicate()
					var sw_comp: String = PartData.get_wheel_compound(sw.part_type)
					sw_b.set_meta("tire_compound", sw_comp)
					var sw_col := CollisionShape3D.new()
					var sw_cyl := CylinderShape3D.new()
					var sw_r: float = PartData.get_wheel_radius(sw.part_type, sw.length_in_voxels)
					sw_cyl.radius = sw_r
					sw_cyl.height = cell_size * 0.38
					sw_col.shape = sw_cyl
					sw_col.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
					sw_b.add_child(sw_col)
					_add_wheel_visual(sw_b, sw_r, sw_comp)
					vehicle_root.add_child(sw_b)
					wheel_bodies.append(sw_b)
					chassis.add_collision_exception_with(sw_b)
					sw_b.add_collision_exception_with(chassis)
					mount_tip.add_collision_exception_with(sw_b)
					sw_b.add_collision_exception_with(mount_tip)
					_secondary_bodies.append(sw_b)
					if sw_is_front:
						var off_x: float = (0.25 * cell_size) if not sw_is_left else (-0.25 * cell_size)
						var k_pos := Vector3(sw_world_pos.x - off_x, sw_world_pos.y, sw_world_pos.z)
						var kn := RigidBody3D.new()
						kn.name = "PistonKnuckle_%d_%d" % [p_idx, sw_i]
						kn.position = k_pos
						kn.mass = 10.0
						kn.can_sleep = false
						var k_col := CollisionShape3D.new()
						var k_sph := SphereShape3D.new()
						k_sph.radius = 0.1
						k_col.shape = k_sph
						k_col.disabled = true
						kn.add_child(k_col)
						vehicle_root.add_child(kn)
						mount_tip.add_collision_exception_with(kn)
						kn.add_collision_exception_with(mount_tip)
						sw_b.add_collision_exception_with(kn)
						kn.add_collision_exception_with(sw_b)
						var sj := HingeJoint3D.new()
						sj.name = "PistonSteerJ_%d_%d" % [p_idx, sw_i]
						sj.position = k_pos
						sj.transform.basis = Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0))
						vehicle_root.add_child(sj)
						sj.node_a = NodePath("../" + mount_tip.name)
						sj.node_b = NodePath("../" + kn.name)
						sj.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
						sj.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-30.0))
						sj.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(30.0))
						sj.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
						sj.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, 0.0)
						sj.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, 1500.0)
						sj.set_meta("wheel_pos", sw.position)
						if is_sub_data_linked:
							steer_joints.append(sj)
						var tj := HingeJoint3D.new()
						tj.name = "PistonTracJ_%d_%d" % [p_idx, sw_i]
						tj.position = k_pos
						tj.transform.basis = Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0))
						vehicle_root.add_child(tj)
						tj.node_a = NodePath("../" + kn.name)
						tj.node_b = NodePath("../" + sw_b.name)
						if is_sub_data_linked:
							traction_joints.append(tj)
							wheel_brake_torques.append(0.0)
					else:
						var tj := HingeJoint3D.new()
						tj.name = "PistonTracJ_%d_%d" % [p_idx, sw_i]
						tj.position = sw_world_pos
						tj.transform.basis = Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0))
						vehicle_root.add_child(tj)
						tj.node_a = NodePath("../" + mount_tip.name)
						tj.node_b = NodePath("../" + sw_b.name)
						if is_sub_data_linked:
							traction_joints.append(tj)
							wheel_brake_torques.append(0.0)

		var p_vis: Node3D = null
		for ch in chassis.get_children():
			if ch.has_node("PistonRod") and ch.position.distance_to(lp_p) < 0.05:
				p_vis = ch as Node3D
				break
		piston_actuators.append({
			"joint": p_joint,
			"anchor": anchor_body,
			"base_mount": base_mount,
			"head": phead,
			"vis": p_vis,
			"rod": p_vis.get_node_or_null("PistonRod") if p_vis != null else null,
			"base_rod_y": cell_size * 0.22,
			"extend_code": OS.find_keycode_from_string(ext_key),
			"retract_code": OS.find_keycode_from_string(ret_key),
			"speed": float(specs["speed"]),
			"stroke": stroke_m,
			"force": float(specs["force"]),
			"target_ext": 0.0,
		})
		p_idx += 1
	if not piston_actuators.is_empty() and ctrl.has_method("set_piston_actuators"):
		ctrl.set_piston_actuators(piston_actuators)

	# Cadenas procedurales entre piñones distantes (Etapa 2 - Fase 2.1)
	var chain_visuals: Array[Node3D] = []
	for link in powertrain_res.chain_links:
		var lp_a: Vector3 = (Vector3(link.sprocket_a.position) - centroid) * micro_cell_size
		var lp_b: Vector3 = (Vector3(link.sprocket_b.position) - centroid) * micro_cell_size
		var axis_vec := Vector3(PartConfig.get_direction_vector(link.sprocket_a.direction))
		var spd_m: float = float(powertrain_res.gear_speeds.get(link.sprocket_a, 1.0))
		var rad_m: float = float(maxi(1, PartData.get_gear_radius(link.sprocket_a.part_type))) * micro_cell_size * 0.85
		var c_vis := ChainMeshBuilder.build_chain_visual(lp_a, lp_b, axis_vec, rad_m, spd_m)
		chassis.add_child(c_vis)
		chain_visuals.append(c_vis)
	if not chain_visuals.is_empty() and ctrl.has_method("set_chain_visuals"):
		ctrl.set_chain_visuals(chain_visuals)

	# Mangueras y conductos flexibles (Etapa 3, excluyendo DATA_BUS que es dinámico por isla)
	if graph != null and "hose_links" in graph and not graph.hose_links.is_empty():
		var by_pos_cfg: Dictionary = {}
		for tc in typed_configs:
			by_pos_cfg[tc.position] = tc
		for h in graph.hose_links:
			if not (h is Dictionary):
				continue
			var pos_a: Vector3i = h.get("a", Vector3i.ZERO)
			var pos_b: Vector3i = h.get("b", Vector3i.ZERO)
			var ptype: int = int(h.get("port_type", PartPortSpec.PortType.FLUID_FUEL))
			if ptype == PartPortSpec.PortType.DATA_BUS:
				continue
			var lp_a: Vector3 = (Vector3(pos_a) - centroid) * micro_cell_size + Vector3(-cell_size * 0.45, 0.0, 0.0)
			var lp_b: Vector3 = (Vector3(pos_b) - centroid) * micro_cell_size + Vector3(cell_size * 0.45, 0.0, 0.0)
			var h_vis := HoseMeshBuilder.build_hose_visual(lp_a, Vector3.LEFT, lp_b, Vector3.RIGHT, ptype)
			chassis.add_child(h_vis)

	# Orugas Todoterreno (Etapa 2 - Fase 2.2): detectar piezas 310/152/349 y envolver ruedas por lado
	var has_tracks := false
	var track_wheels_by_x: Dictionary = {}
	for c in typed_configs:
		if PartData.is_tank_track_part(c.part_type):
			has_tracks = true
		if c.part_type == 152: # PART_TANK_TRACK_WHEEL
			var xk: int = c.position.x
			if not track_wheels_by_x.has(xk):
				track_wheels_by_x[xk] = []
			track_wheels_by_x[xk].append(c)
	if has_tracks and "skid_steering_enabled" in ctrl:
		ctrl.skid_steering_enabled = true
	if graph != null and "track_links" in graph and not graph.track_links.is_empty():
		if "skid_steering_enabled" in ctrl:
			ctrl.skid_steering_enabled = true
		for tpair in graph.track_links:
			if not (tpair is Dictionary):
				continue
			var pos_a: Vector3i = tpair.get("a", Vector3i.ZERO)
			var pos_b: Vector3i = tpair.get("b", Vector3i.ZERO)
			var wa: PartConfig = null
			var wb: PartConfig = null
			for w_cfg in wheels:
				if w_cfg.position == pos_a: wa = w_cfg
				elif w_cfg.position == pos_b: wb = w_cfg
			if wa != null and wb != null:
				var lp_a: Vector3 = (Vector3(wa.position) - centroid) * micro_cell_size
				var lp_b: Vector3 = (Vector3(wb.position) - centroid) * micro_cell_size
				var ax_w := Vector3(PartConfig.get_direction_vector(wa.direction))
				var rad_w: float = PartData.get_wheel_radius(wa.part_type, wa.length_in_voxels)
				var t_vis_pair := ChainMeshBuilder.build_tank_track_visual(lp_a, lp_b, ax_w, rad_w, 1.0)
				chassis.add_child(t_vis_pair)
				chain_visuals.append(t_vis_pair)
	for xk in track_wheels_by_x.keys():
		var side_wheels: Array = track_wheels_by_x[xk]
		if side_wheels.size() >= 2:
			var w_min: PartConfig = side_wheels[0]
			var w_max: PartConfig = side_wheels[0]
			for sw in side_wheels:
				if sw.position.z < w_min.position.z: w_min = sw
				if sw.position.z > w_max.position.z: w_max = sw
			var lp_f: Vector3 = (Vector3(w_min.position) - centroid) * micro_cell_size
			var lp_b: Vector3 = (Vector3(w_max.position) - centroid) * micro_cell_size
			var t_vis := ChainMeshBuilder.build_tank_track_visual(lp_f, lp_b, Vector3.RIGHT, PartData.get_wheel_radius(152, w_min.length_in_voxels), 1.0)
			chassis.add_child(t_vis)
			chain_visuals.append(t_vis)
	if not chain_visuals.is_empty() and ctrl.has_method("set_chain_visuals"):
		ctrl.set_chain_visuals(chain_visuals)

	# Sintetizador matemático de audio en tiempo real (Fase M3)
	if has_engine:
		var synth := EngineAudioSynthScript.new()
		synth.name = "EngineAudioSynth"
		chassis.add_child(synth)
		var phases: Array[float] = [0.0]
		var muffler := false
		var is_elec: bool = (powertrain_res.dominant_motor_family == 1)
		if not powertrain_res.modular_assemblies.is_empty():
			var asm = powertrain_res.modular_assemblies[0]
			phases = asm.firing_phases
			muffler = asm.has_muffler
		elif powertrain_res.dominant_motor_family == 3: # V_ENGINE
			phases = [0.0, PI * 0.5, PI, PI * 1.5, 2.0 * PI, 2.5 * PI, 3.0 * PI, 3.5 * PI]
		synth.configure(phases, muffler, is_elec)
		if ctrl.has_method("set_audio_synth"):
			ctrl.set_audio_synth(synth)

	# Precálculo de Aerodinámica y Fluidos (Etapa 4 - Túnel de Viento Virtual)
	var aero_val := AerodynamicsValidator.new()
	aero_val.validate(graph)
	ctrl.fluid_stats = aero_val.fluid_stats

	chassis.set_meta("engine_force", powertrain_res.total_torque)
	chassis.set_meta("has_motor", has_engine)
	chassis.set_meta("has_wheels", has_wheels)
	chassis.set_meta("gear_ratio", powertrain_res.total_ratio)

func _create_piston_rot_joint(
	root_node: Node3D,
	body_a: RigidBody3D,
	body_b: RigidBody3D,
	pos: Vector3,
	base_basis: Basis,
	jtype: String,
	axis_str: String,
	angle_deg: float,
	jname: String
) -> void:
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

# ─── Generación de Islas Secundarias (Física Independiente) ───────────────────
func _spawn_secondary_island(configs: Array, island_idx: int, spawn_pos: Vector3, primary_centroid: Vector3, is_data_linked: bool = false, input_bus: InputSystem.InputBus = null) -> Dictionary:
	var created_joints: Array[HingeJoint3D] = []
	var created_steer_joints: Array[HingeJoint3D] = []
	if configs.is_empty():
		return { "traction_joints": created_joints, "steer_joints": created_steer_joints }

	var wheels: Array[PartConfig] = []
	var structure: Array[PartConfig] = []
	for raw in configs:
		var c := raw as PartConfig
		if PartData.is_wheel(c.part_type):
			wheels.append(c)
		else:
			structure.append(c)

	var centroid := _calculate_centroid(configs)

	var wheel_r: float = cell_size * 0.5
	if not wheels.is_empty():
		wheel_r = PartData.get_wheel_radius(wheels[0].part_type, wheels[0].length_in_voxels)
	var spawn_y: float = spawn_pos.y + wheel_r + 0.15
	var world_pos := Vector3(spawn_pos.x, spawn_y, spawn_pos.z)
	# Posición en el mundo relativa a la posición original del ensamblado
	var island_world_pos: Vector3 = world_pos + (centroid - primary_centroid) * micro_cell_size

	var pmat := PhysicsMaterial.new()
	pmat.friction = 1.1
	pmat.rough = true
	pmat.bounce = 0.05

	# Caso 1: La isla secundaria está formada ÚNICAMENTE por ruedas sueltas (sin estructura)
	if structure.is_empty() and not wheels.is_empty():
		for i in wheels.size():
			var w := wheels[i]
			var lp: Vector3 = (Vector3(w.position) - centroid) * micro_cell_size
			var wheel_world_pos: Vector3 = island_world_pos + lp

			var body := RigidBody3D.new()
			body.name = "Island_%d" % island_idx if wheels.size() == 1 else ("IslandWheel_%d_%d" % [island_idx, i])
			body.position = wheel_world_pos
			body.mass = 16.0
			body.can_sleep = false
			body.linear_damp = 0.2
			body.angular_damp = 1.5
			body.physics_material_override = pmat

			var col := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			var this_w_r: float = PartData.get_wheel_radius(w.part_type, w.length_in_voxels)
			cyl.radius = this_w_r
			cyl.height = cell_size * 0.38
			col.shape = cyl
			col.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
			body.add_child(col)

			_add_wheel_visual(body, this_w_r)
			vehicle_root.add_child(body)

			if chassis != null:
				chassis.add_collision_exception_with(body)
				body.add_collision_exception_with(chassis)
			for other in _secondary_bodies:
				if is_instance_valid(other):
					other.add_collision_exception_with(body)
					body.add_collision_exception_with(other)
			_secondary_bodies.append(body)
		return { "traction_joints": created_joints, "steer_joints": created_steer_joints }

	# Caso 2: La isla tiene estructura (chasis suelto, engranajes flotantes o remolque)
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
		if not PartData.is_gear(pt):
			is_only_gear = false

	# Si es solo un engranaje flotante, masa ligera (~1.5 kg); si es carrocería, al menos 15 kg
	body.mass = maxf(1.5 if is_only_gear else 15.0, total_m)
	vehicle_root.add_child(body)

	# Excepción de colisión mutua con el chasis principal y otras islas para evitar explosiones
	if chassis != null:
		chassis.add_collision_exception_with(body)
		body.add_collision_exception_with(chassis)
	for other in _secondary_bodies:
		if is_instance_valid(other):
			other.add_collision_exception_with(body)
			body.add_collision_exception_with(other)
	_secondary_bodies.append(body)

	for raw in structure:
		var c := raw as PartConfig
		var lp: Vector3 = (Vector3(c.position) - centroid) * micro_cell_size
		var col := CollisionShape3D.new()
		var lp_offset := Vector3.ZERO

		if PartData.is_axle(c.part_type):
			var cyl := CylinderShape3D.new()
			var axle_len: float = float(c.length_in_voxels if c.length_in_voxels > 0 else 3) * micro_cell_size
			cyl.radius = micro_cell_size * 0.45
			cyl.height = axle_len * 0.95
			col.shape = cyl
			match c.direction:
				0: col.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
				2: col.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
				1: col.rotation = Vector3(0.0, 0.0, deg_to_rad(-90.0))
				3: col.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
				4: col.rotation = Vector3.ZERO
				5: col.rotation = Vector3(deg_to_rad(180.0), 0.0, 0.0)
		elif PartData.is_gear(c.part_type):
			var cyl := CylinderShape3D.new()
			var g_rad: float = float(PartData.get_gear_radius(c.part_type)) * (cell_size * 0.5)
			cyl.radius = maxf(micro_cell_size, g_rad)
			cyl.height = cell_size * 0.22
			col.shape = cyl
			match c.direction:
				0: col.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
				2: col.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
				1: col.rotation = Vector3(0.0, 0.0, deg_to_rad(-90.0))
				3: col.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
				4: col.rotation = Vector3.ZERO
				5: col.rotation = Vector3(deg_to_rad(180.0), 0.0, 0.0)
		elif PartData.is_furnace(c.part_type) or PartData.is_press(c.part_type):
			# Túnel pasante libre de colisión central en isla secundaria
			_add_tunnel_machine_colliders(body, lp, cell_size, c.direction, c.rotation)
		else:
			var box := BoxShape3D.new()
			box.size = Vector3.ONE * cell_size * 0.92
			col.shape = box

		if not (PartData.is_furnace(c.part_type) or PartData.is_press(c.part_type)):
			col.position = lp + lp_offset
			body.add_child(col)

		var visual := PartMeshFactory.create_visual_node(c, cell_size)
		visual.position = lp
		_part_body_map[c.position] = { "body": body, "local_pos": lp }
		body.add_child(visual)

		if PartData.is_extractor(c.part_type):
			var extractor_ctrl := BlockExtractorController.new()
			extractor_ctrl.name = "ExtractorCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			extractor_ctrl.position = lp
			PartMeshFactory._apply_part_basis(extractor_ctrl, c.direction, c.rotation)
			extractor_ctrl.visual_node = visual
			body.add_child(extractor_ctrl)
		elif PartData.is_conveyor(c.part_type):
			var conveyor_ctrl := BlockConveyorController.new()
			conveyor_ctrl.name = "ConveyorCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			conveyor_ctrl.position = lp
			PartMeshFactory._apply_part_basis(conveyor_ctrl, c.direction, c.rotation)
			conveyor_ctrl.visual_node = visual
			var a_col := CollisionShape3D.new()
			var a_box := BoxShape3D.new()
			a_box.size = Vector3(cell_size * 0.85, cell_size * 0.35, cell_size * 0.95)
			a_col.shape = a_box
			a_col.position = Vector3(0.0, cell_size * 0.18, 0.0)
			conveyor_ctrl.add_child(a_col)
			body.add_child(conveyor_ctrl)
		elif PartData.is_furnace(c.part_type):
			var furnace_ctrl := BlockFurnaceController.new()
			furnace_ctrl.name = "FurnaceCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			furnace_ctrl.position = lp
			PartMeshFactory._apply_part_basis(furnace_ctrl, c.direction, c.rotation)
			furnace_ctrl.setup(visual, cell_size)
			body.add_child(furnace_ctrl)
		elif PartData.is_press(c.part_type):
			var press_ctrl := BlockPressController.new()
			press_ctrl.name = "PressCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			press_ctrl.position = lp
			PartMeshFactory._apply_part_basis(press_ctrl, c.direction, c.rotation)
			press_ctrl.setup(visual, cell_size)
			body.add_child(press_ctrl)
		elif PartData.is_sell_zone(c.part_type):
			var sell_ctrl := BlockSellZoneController.new()
			sell_ctrl.name = "SellZoneCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			sell_ctrl.position = lp
			PartMeshFactory._apply_part_basis(sell_ctrl, c.direction, c.rotation)
			sell_ctrl.setup(visual, cell_size)
			body.add_child(sell_ctrl)
		elif PartData.is_storage_hopper(c.part_type):
			var hopper_ctrl := BlockStorageHopperController.new()
			hopper_ctrl.name = "HopperCtrl_%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
			hopper_ctrl.position = lp
			PartMeshFactory._apply_part_basis(hopper_ctrl, c.direction, c.rotation)
			hopper_ctrl.setup(visual, cell_size)
			body.add_child(hopper_ctrl)

	# Si la isla secundaria contiene remolque con ruedas articuladas (y dirección si tiene Bus de Datos)
	var min_z: float = INF
	var max_z: float = -INF
	for w in wheels:
		var lz: float = (float(w.position.z) - centroid.z) * micro_cell_size
		if lz < min_z: min_z = lz
		if lz > max_z: max_z = lz

	for i in wheels.size():
		var w := wheels[i]
		var lp: Vector3 = (Vector3(w.position) - centroid) * micro_cell_size
		var wheel_world_pos: Vector3 = island_world_pos + lp
		var is_front: bool = false
		if input_bus != null and input_bus.has_wire_for_port(w.position, "steer"):
			is_front = true
		elif is_data_linked:
			is_front = (lp.z <= (min_z + max_z) * 0.5) or (absf(max_z - min_z) < 0.1)
		var is_left: bool = (lp.x < 0.0)

		var wb := RigidBody3D.new()
		wb.name = "SecWheel_%d_%d" % [island_idx, i]
		wb.position = wheel_world_pos
		wb.mass = 16.0
		wb.can_sleep = false
		wb.physics_material_override = pmat.duplicate()
		var tire_compound: String = PartData.get_wheel_compound(w.part_type)
		wb.set_meta("tire_compound", tire_compound)

		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		var this_wheel_r: float = PartData.get_wheel_radius(w.part_type, w.length_in_voxels)
		cyl.radius = this_wheel_r
		cyl.height = cell_size * 0.38
		col.shape = cyl
		col.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		wb.add_child(col)

		_add_wheel_visual(wb, this_wheel_r, tire_compound)
		vehicle_root.add_child(wb)

		body.add_collision_exception_with(wb)
		wb.add_collision_exception_with(body)
		if chassis != null:
			chassis.add_collision_exception_with(wb)
			wb.add_collision_exception_with(chassis)
		for other in _secondary_bodies:
			if is_instance_valid(other):
				other.add_collision_exception_with(wb)
				wb.add_collision_exception_with(other)
		_secondary_bodies.append(wb)

		if is_front:
			var offset_x: float = (0.25 * cell_size) if not is_left else (-0.25 * cell_size)
			var knuckle_pos := Vector3(wheel_world_pos.x - offset_x, wheel_world_pos.y, wheel_world_pos.z)
			var knuckle := RigidBody3D.new()
			knuckle.name = "SecKnuckle_%d_%d" % [island_idx, i]
			knuckle.position = knuckle_pos
			knuckle.mass = 10.0
			knuckle.can_sleep = false
			var k_col := CollisionShape3D.new()
			var k_sph := SphereShape3D.new()
			k_sph.radius = 0.1
			k_col.shape = k_sph
			k_col.disabled = true
			knuckle.add_child(k_col)
			vehicle_root.add_child(knuckle)
			body.add_collision_exception_with(knuckle)
			knuckle.add_collision_exception_with(body)
			wb.add_collision_exception_with(knuckle)
			knuckle.add_collision_exception_with(wb)

			var steer_j := HingeJoint3D.new()
			steer_j.name = "SecSteerJ_%d_%d" % [island_idx, i]
			steer_j.position = knuckle_pos
			steer_j.transform.basis = Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0))
			vehicle_root.add_child(steer_j)
			steer_j.node_a = NodePath("../" + body.name)
			steer_j.node_b = NodePath("../" + knuckle.name)
			steer_j.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
			steer_j.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-30.0))
			steer_j.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(30.0))
			steer_j.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
			steer_j.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, 0.0)
			steer_j.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, 1500.0)
			steer_j.set_meta("wheel_pos", w.position)
			if is_data_linked:
				created_steer_joints.append(steer_j)

			var trac_j := HingeJoint3D.new()
			trac_j.name = "SecTracJ_%d_%d" % [island_idx, i]
			trac_j.position = knuckle_pos
			trac_j.transform.basis = Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0))
			vehicle_root.add_child(trac_j)
			trac_j.node_a = NodePath("../" + knuckle.name)
			trac_j.node_b = NodePath("../" + wb.name)
			if is_data_linked:
				created_joints.append(trac_j)
		else:
			var trac_j := HingeJoint3D.new()
			trac_j.name = "SecTracJ_%d_%d" % [island_idx, i]
			trac_j.position = wheel_world_pos
			trac_j.transform.basis = Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0))
			vehicle_root.add_child(trac_j)

			trac_j.node_a = NodePath("../" + body.name)
			trac_j.node_b = NodePath("../" + wb.name)
			if is_data_linked:
				created_joints.append(trac_j)

	return { "traction_joints": created_joints, "steer_joints": created_steer_joints }

# ─── Visuales ─────────────────────────────────────────────────────────────────
func _add_wheel_visual(parent: Node3D, radius: float, tire_compound: String = "street") -> void:
	var visual := PartMeshFactory.create_wheel_visual(radius, cell_size)
	# Rotar 90 grados en Z para alinear el eje de rodadura Y local con el eje transversal X del collider de rueda
	visual.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	if tire_compound == "mud_terrain":
		visual.scale = Vector3(1.0, 1.15, 1.0) # Banda más ancha todoterreno
	parent.add_child(visual)

func _add_box_visual(parent: Node3D, local_pos: Vector3, part_type: int) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * cell_size * 0.88
	mi.mesh = bm
	mi.position = local_pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _color_for(part_type)
	if PartData.is_motor(part_type):
		mat.emission_enabled = true
		mat.emission = _color_for(part_type) * 0.35
	mi.material_override = mat
	parent.add_child(mi)

func _color_for(part_type: int) -> Color:
	if PartData.is_motor(part_type): return Color(0.95, 0.42, 0.12)
	if PartData.is_gear(part_type):  return Color(0.90, 0.75, 0.15)
	if PartData.is_axle(part_type):  return Color(0.40, 0.80, 0.50)
	return Color(0.35, 0.55, 0.90)

## Crea colisionadores segmentados para máquinas con túnel pasante (Horno y Prensa)
## permitiendo el tránsito libre y despejado de recursos a ras de cinta (Y=0.0) de entrada a salida.
static func _add_tunnel_machine_colliders(parent: Node3D, lp: Vector3, p_cell_size: float, direction: int, rotation: int) -> void:
	# 1. Techo / Piso 2
	var top_col := CollisionShape3D.new()
	var top_box := BoxShape3D.new()
	top_box.size = Vector3(p_cell_size * 0.90, p_cell_size * 1.15, p_cell_size * 0.90)
	top_col.shape = top_box
	PartMeshFactory._apply_part_basis(top_col, direction, rotation)
	top_col.position = lp + top_col.basis * Vector3(0.0, p_cell_size * 0.90, 0.0)
	parent.add_child(top_col)

	# 2. Base inferior (debajo de la cota de la cinta Y=0.0)
	var bot_col := CollisionShape3D.new()
	var bot_box := BoxShape3D.new()
	bot_box.size = Vector3(p_cell_size * 0.90, p_cell_size * 0.22, p_cell_size * 0.90)
	bot_col.shape = bot_box
	PartMeshFactory._apply_part_basis(bot_col, direction, rotation)
	bot_col.position = lp + bot_col.basis * Vector3(0.0, -p_cell_size * 0.25, 0.0)
	parent.add_child(bot_col)

	# 3. Paredes laterales guía (-X y +X)
	for x_dir in [-1.0, 1.0]:
		var wall_col := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(p_cell_size * 0.12, p_cell_size * 0.55, p_cell_size * 0.90)
		wall_col.shape = wall_box
		PartMeshFactory._apply_part_basis(wall_col, direction, rotation)
		wall_col.position = lp + wall_col.basis * Vector3(x_dir * p_cell_size * 0.39, p_cell_size * 0.14, 0.0)
		parent.add_child(wall_col)
