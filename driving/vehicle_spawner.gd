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

	# ── 2. Generar Islas Secundarias (Cuerpos Físicos Separados) ─────────────────
	for idx in range(1, islands.size()):
		var sec_configs: Array = islands[idx]
		_spawn_secondary_island(sec_configs, idx, spawn_pos, primary_centroid)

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
	var wheels: Array[PartConfig] = []
	var motors: Array[PartConfig] = []
	var structure: Array[PartConfig] = []

	for raw in configs:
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
		chassis.add_child(visual)

		if visual.has_node("Rotator"):
			gear_rotators.append({ "node": visual.get_node("Rotator"), "config": c, "visual": visual })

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

			steer_j.node_a = NodePath("../" + chassis.name)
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

			trac_j.node_a = NodePath("../" + chassis.name)
			trac_j.node_b = NodePath("../" + wb.name)
			traction_joints.append(trac_j)

	# Tren Motriz y Resolución de Engranajes
	var typed_configs: Array[PartConfig] = []
	for raw in configs:
		typed_configs.append(raw as PartConfig)

	var powertrain_res: PowertrainSolver.PowertrainResult = PowertrainSolver.solve(typed_configs, wheels)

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

	# Precálculo de Aerodinámica y Fluidos (Etapa 4 - Túnel de Viento Virtual)
	var aero_val := AerodynamicsValidator.new()
	aero_val.validate(graph)
	ctrl.fluid_stats = aero_val.fluid_stats

	chassis.set_meta("engine_force", powertrain_res.total_torque)
	chassis.set_meta("has_motor", has_engine)
	chassis.set_meta("has_wheels", has_wheels)
	chassis.set_meta("gear_ratio", powertrain_res.total_ratio)

# ─── Generación de Islas Secundarias (Física Independiente) ───────────────────
func _spawn_secondary_island(configs: Array, island_idx: int, spawn_pos: Vector3, primary_centroid: Vector3) -> void:
	if configs.is_empty():
		return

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
		return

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

	# Si la isla secundaria contiene remolque con ruedas articuladas
	for i in wheels.size():
		var w := wheels[i]
		var lp: Vector3 = (Vector3(w.position) - centroid) * micro_cell_size
		var wheel_world_pos: Vector3 = island_world_pos + lp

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

		var trac_j := HingeJoint3D.new()
		trac_j.name = "SecTracJ_%d_%d" % [island_idx, i]
		trac_j.position = wheel_world_pos
		trac_j.transform.basis = Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0))
		vehicle_root.add_child(trac_j)

		trac_j.node_a = NodePath("../" + body.name)
		trac_j.node_b = NodePath("../" + wb.name)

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
