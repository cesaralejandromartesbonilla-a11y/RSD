## spawner_arcade_builder.gd
## Construye el vehículo en modo Arcade (cuerpo rígido único + ruedas visuales
## sincronizadas por raycast) reutilizando PowertrainSolver, audio, cadenas y aero.

class_name SpawnerArcadeBuilder
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const AerodynamicsValidator = preload("res://core/validators/aerodynamics_validator.gd")
const InputSystem = preload("res://core/input_system.gd")
const DriveControllerScript = preload("res://driving/drive_controller.gd")
const ArcadeDriveBackend = preload("res://driving/backends/arcade_drive_backend.gd")
const ArcadeDriftFX = preload("res://driving/backends/arcade_drift_fx.gd")
const SpawnerWheelRigBuilder = preload("res://driving/spawner/spawner_wheel_rig_builder.gd")
const SpawnerAttachmentsBuilder = preload("res://driving/spawner/spawner_attachments_builder.gd")
const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

## Bonus SUAVE de engranajes conectados en Arcade (A4).
##
## El ratio del tren motriz modula la velocidad punta (exponente 0.35) y el par
## (exponente -0.25) con límites estrechos. Objetivo: notar el overdrive sin
## convertir el vehículo en otro, y sin volver a dejarlo sin tracción (el par
## nunca baja del pool global de motores).
static func apply_power_bonus(powertrain_res, pool_torque: float) -> Dictionary:
	var ratio: float = clampf(powertrain_res.total_ratio, 0.5, 2.5)
	var speed_factor: float = clampf(pow(ratio, 0.35), 0.85, 1.25)
	var torque_factor: float = clampf(pow(1.0 / ratio, 0.25), 0.85, 1.15)
	var base_speed: float = powertrain_res.max_wheel_speed
	if base_speed <= 0.0:
		base_speed = 35.0
	var torque: float = maxf(powertrain_res.total_torque * torque_factor, maxf(pool_torque, 20.0))
	return {
		"torque": torque,
		"max_speed": base_speed * speed_factor,
		"ratio": ratio,
		"speed_factor": speed_factor,
		"torque_factor": torque_factor,
	}

static func build_arcade_vehicle(
	chassis: RigidBody3D,
	vehicle_root: Node3D,
	configs: Array,
	wheels: Array[PartConfig],
	structure: Array[PartConfig],
	gear_rotators: Array[Dictionary],
	centroid: Vector3,
	cell_size: float,
	micro_cell_size: float,
	input_bus: InputSystem.InputBus,
	graph: Node
) -> Node:
	# Centro de masa ponderado real (ligeramente rebajado para estabilidad Arcade)
	var total_m: float = 0.0
	var com_sum := Vector3.ZERO
	for c in structure:
		var m: float = maxf(1.0, PartData.get_mass(c.part_type))
		total_m += m
		com_sum += ((Vector3(c.position) - centroid) * micro_cell_size) * m
	for w in wheels:
		var wm: float = 12.0
		total_m += wm
		com_sum += ((Vector3(w.position) - centroid) * micro_cell_size) * wm
	chassis.mass = maxf(45.0, total_m)
	chassis.linear_damp = 0.08
	chassis.angular_damp = 1.6
	# Evitar que el vientre del chasis se clave en el suelo con ruedas S/M o al aterrizar
	var belly_mat := PhysicsMaterial.new()
	belly_mat.friction = 0.12
	belly_mat.bounce = 0.0
	chassis.physics_material_override = belly_mat
	chassis.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	var com := (com_sum / maxf(total_m, 1.0)) if total_m > 0.0 else Vector3.ZERO
	chassis.center_of_mass = Vector3(com.x, com.y - 0.18, com.z)

	var typed_configs: Array[PartConfig] = []
	for raw in configs:
		typed_configs.append(raw as PartConfig)
	var chain_pairs: Array = graph.chain_links if (graph != null and "chain_links" in graph) else []
	var powertrain_res := PowertrainSolver.solve(typed_configs, wheels, chain_pairs)
	var brake_torques := SpawnerAttachmentsBuilder.compute_wheel_brake_torques(typed_configs, wheels, input_bus)

	var susp_vis_by_pos: Dictionary = {}
	for ch in chassis.get_children():
		if ch.has_meta("part_config"):
			var scfg := ch.get_meta("part_config") as PartConfig
			if scfg != null and PartData.is_suspension(scfg.part_type):
				susp_vis_by_pos[scfg.position] = ch

	var min_z: float = INF
	var max_z: float = -INF
	var has_any_steer_wire: bool = false
	for w in wheels:
		var lz: float = (float(w.position.z) - centroid.z) * micro_cell_size
		min_z = minf(min_z, lz)
		max_z = maxf(max_z, lz)
		if input_bus != null and input_bus.has_wire_for_port(w.position, "steer"):
			has_any_steer_wire = true

	# Pool global de potencia en Arcade: suma todos los motores instalados sin exigir cadena mecánica
	var arcade_pool_torque: float = 0.0
	for tc in typed_configs:
		if PartData.is_motor(tc.part_type):
			arcade_pool_torque += PartData.get_props(tc.part_type).torque_output
	for asm in powertrain_res.modular_assemblies:
		if asm.torque_output > 0.0:
			arcade_pool_torque += asm.torque_output
	if powertrain_res.has_engine:
		# En Arcade los engranajes/overdrive no dejan el vehículo sin empuje útil:
		# conservar al menos el par global de todos los motores instalados.
		if powertrain_res.powered_wheel_indices.is_empty():
			powertrain_res.total_ratio = 1.0
			powertrain_res.total_torque = maxf(arcade_pool_torque, 20.0)
			powertrain_res.max_wheel_speed = 35.0
		# A4: bonus SUAVE de engranajes conectados (aceleración vs punta) sin
		# volver a desconectar ruedas.
		var bonus: Dictionary = apply_power_bonus(powertrain_res, arcade_pool_torque)
		powertrain_res.total_torque = float(bonus["torque"])
		powertrain_res.max_wheel_speed = float(bonus["max_speed"])
		powertrain_res.powertrain_summary = "⚡ Arcade AWD (%.0f Nm · ×%.2f vel)" % [
			powertrain_res.total_torque, float(bonus["speed_factor"])
		]

	var wheel_specs: Array[Dictionary] = []
	for i in wheels.size():
		var w := wheels[i]
		var lp: Vector3 = (Vector3(w.position) - centroid) * micro_cell_size
		var wheel_r: float = PartData.get_wheel_radius(w.part_type, w.length_in_voxels)
		var compound: String = PartData.get_wheel_compound(w.part_type)
		var is_front: bool = false
		var steer_inverted: bool = false
		if has_any_steer_wire and input_bus != null:
			var wire = input_bus.get_wire_for_port(w.position, "steer")
			if wire != null:
				is_front = true
				steer_inverted = bool(wire.inverted)
		else:
			is_front = (lp.z <= (min_z + max_z) * 0.5) or (absf(max_z - min_z) < 0.1)
		var is_driven: bool = powertrain_res.has_engine

		# Rueda visual (Pivot = dirección/compresión, Spin = rotación de rodadura)
		var piv := Node3D.new()
		piv.name = "ArcadeWheelPivot_" + str(i)
		piv.position = lp
		chassis.add_child(piv)

		var spin := Node3D.new()
		spin.name = "Spin"
		piv.add_child(spin)
		SpawnerWheelRigBuilder.add_wheel_visual(spin, wheel_r, cell_size, compound)
		var drift_fx := ArcadeDriftFX.create_wheel_particles(piv, wheel_r)

		var susp_vis: Node3D = null
		var cardan_node: Node3D = null
		var cardan_mult: float = 1.0
		var outer_pos_z := true
		var rest_len := maxf(0.28, cell_size * 0.48 - wheel_r + 0.12)
		for sc_raw in configs:
			var sc := sc_raw as PartConfig
			if sc != null and PartData.is_suspension(sc.part_type) and Vector3(sc.position - w.position).length() <= 3.5:
				var s_specs: Dictionary = PartData.get_suspension_specs(sc.part_type)
				rest_len = maxf(0.24, float(s_specs.get("travel", 0.24)) * 1.25)
				susp_vis = susp_vis_by_pos.get(sc.position, null)
				if susp_vis != null:
					outer_pos_z = ((susp_vis.transform.affine_inverse() * lp).z >= 0.0)
					cardan_node = susp_vis.get_node_or_null("CardanPivot/CardanRotator")
					cardan_mult = maxf(0.5, absf(float(powertrain_res.gear_speeds.get(sc, 1.0))))
				break

		wheel_specs.append({
			"local_pos": lp,
			"radius": wheel_r,
			"rest_len": rest_len,
			"spring_k": chassis.mass * 20.0 / maxf(float(wheels.size()) / 4.0, 0.5),
			"damper_c": chassis.mass * 3.4 / maxf(float(wheels.size()) / 4.0, 0.5),
			"is_front": is_front,
			"steer_inverted": steer_inverted,
			"is_driven": is_driven,
			"tire_compound": compound,
			"brake_torque": brake_torques[i] if i < brake_torques.size() else 0.0,
			"visual_pivot": piv,
			"visual_spin": spin,
			"drift_fx": drift_fx,
			"susp_vis": susp_vis,
			"cardan": cardan_node,
			"cardan_speed_mult": cardan_mult,
			"outer_pos_z": outer_pos_z,
		})

	var active_rotators: Array[Dictionary] = []
	for entry in gear_rotators:
		var cfg: PartConfig = entry["config"]
		active_rotators.append({ "node": entry["node"], "speed_mult": powertrain_res.gear_speeds.get(cfg, 0.0), "config": cfg, "visual": entry.get("visual") })

	var backend := ArcadeDriveBackend.new()
	backend.configure(chassis, wheel_specs, 30.0)

	var ctrl := DriveControllerScript.new()
	ctrl.name = "DriveController"
	ctrl.wear_enabled = false  # gear_fatigue exclusivo de Simulación en el MVP
	ctrl.set_backend(backend)
	vehicle_root.add_child(ctrl)
	var empty_steer: Array[HingeJoint3D] = []
	var empty_trac: Array[HingeJoint3D] = []
	var empty_wheels: Array[RigidBody3D] = []
	ctrl.setup(chassis, empty_steer, empty_trac, empty_wheels, powertrain_res, active_rotators, powertrain_res.has_engine, not wheels.is_empty(), input_bus)

	var piston_animators := SpawnerAttachmentsBuilder.bind_piston_animators(chassis, powertrain_res, cell_size)
	if not piston_animators.is_empty(): ctrl.set_piston_animators(piston_animators)

	var hose_list_prim: Array = graph.hose_links if (graph != null and "hose_links" in graph) else []
	var fuel_info := SpawnerAttachmentsBuilder.resolve_fuel_system(typed_configs, hose_list_prim, powertrain_res, graph)
	ctrl.set_fuel_system(fuel_info["enabled"], fuel_info["clusters"], fuel_info["has_combustion"])

	var chain_visuals := SpawnerAttachmentsBuilder.build_chain_and_track_visuals(chassis, ctrl, typed_configs, wheels, powertrain_res, centroid, micro_cell_size, graph)
	if not chain_visuals.is_empty(): ctrl.set_chain_visuals(chain_visuals)
	SpawnerAttachmentsBuilder.build_static_hoses(chassis, hose_list_prim, centroid, cell_size, micro_cell_size)

	if powertrain_res.has_engine:
		SpawnerAttachmentsBuilder.setup_engine_audio(chassis, ctrl, powertrain_res)

	var aero_val := AerodynamicsValidator.new()
	aero_val.validate(graph)
	ctrl.fluid_stats = aero_val.fluid_stats

	chassis.set_meta("engine_force", powertrain_res.total_torque)
	chassis.set_meta("has_motor", powertrain_res.has_engine)
	chassis.set_meta("has_wheels", not wheels.is_empty())
	chassis.set_meta("gear_ratio", powertrain_res.total_ratio)
	chassis.set_meta("physics_mode", "arcade")

	# ── Bloques de fuerza (Wave 0): un único punto de extensión ────────────
	# BlockRegistry devuelve [] si ningún track registró providers, así que
	# este hook es un no-op hasta que T1..T5 añadan sus registros.
	var force_providers := BlockRegistry.build_for(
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

	return ctrl
