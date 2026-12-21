## spawner_attachments_builder.gd
## Vinculación de animadores de pistón/suspensión, frenos cableados, combustible,
## cadenas, orugas, mangueras y audio del motor para VehicleSpawner.

class_name SpawnerAttachmentsBuilder
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const FluidTankSolver = preload("res://core/fluid_tank_solver.gd")
const HoseNetworkSolver = preload("res://core/hose_network_solver.gd")
const PartPortSpec = preload("res://core/part_port_spec.gd")
const ChainMeshBuilder = preload("res://core/meshes/chain_mesh_builder.gd")
const HoseMeshBuilder = preload("res://core/meshes/hose_mesh_builder.gd")
const EngineAudioSynthScript = preload("res://audio/engine_audio_synth.gd")
const InputSystem = preload("res://core/input_system.gd")

static func bind_piston_animators(chassis: RigidBody3D, powertrain_res, cell_size: float) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if powertrain_res.modular_assemblies.is_empty():
		return list
	var phase_by_cyl: Dictionary = {}
	for asm in powertrain_res.modular_assemblies:
		for unit in asm.cylinders:
			phase_by_cyl[unit.cylinder] = unit.phase_offset_rad
	for child in chassis.get_children():
		if child.has_node("Piston"):
			var p_node: Node3D = child.get_node("Piston") as Node3D
			var cfg: PartConfig = p_node.get_meta("part_config", null) as PartConfig
			if cfg != null and phase_by_cyl.has(cfg):
				list.append({ "node": p_node, "phase": float(phase_by_cyl[cfg]), "stroke": cell_size * 0.14 })
	return list

static func bind_suspension_animators(chassis: RigidBody3D, wheel_bodies: Array[RigidBody3D], world_pos: Vector3, powertrain_res) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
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
				var w_local_in_susp: Vector3 = s_vis.transform.affine_inverse() * (wb.position - world_pos)
				list.append({
					"vis": s_vis, "wheel": wb,
					"rest_y": float(wb.get_meta("rest_local_y", 0.0)),
					"outer_is_pos_z": (w_local_in_susp.z >= 0.0),
					"cardan": s_vis.get_node_or_null("CardanPivot/CardanRotator"),
					"speed_mult": float(powertrain_res.gear_speeds.get(s_cfg, 1.0)),
				})
	return list

static func compute_wheel_brake_torques(typed_configs: Array[PartConfig], wheels: Array[PartConfig], input_bus: InputSystem.InputBus) -> Array[float]:
	var torques: Array[float] = []
	torques.resize(wheels.size())
	torques.fill(0.0)
	var wired_brakes: Array[PartConfig] = []
	for bc in typed_configs:
		if PartData.is_brake(bc.part_type) and (input_bus == null or input_bus.has_wire_for_port(bc.position, "brake")):
			wired_brakes.append(bc)
	if wired_brakes.is_empty():
		return torques
	for wi in range(wheels.size()):
		var wcfg := wheels[wi]
		var brk_sum: float = 0.0
		for bc in wired_brakes:
			var on_wheel: bool = Vector3(bc.position - wcfg.position).length() <= 3.5
			var on_same_axle: bool = false
			if not on_wheel:
				for ax in typed_configs:
					if PartData.is_axle(ax.part_type) and PowertrainSolver._is_wheel_connected_to_driving_part(wcfg, ax) and PowertrainSolver._is_same_shaft(bc, ax):
						on_same_axle = true
						break
			if on_wheel or on_same_axle:
				brk_sum += PartData.get_brake_torque(bc.part_type)
		torques[wi] = brk_sum
	return torques

static func resolve_fuel_system(typed_configs: Array[PartConfig], hose_list: Array, powertrain_res, graph: Node) -> Dictionary:
	var tank_clusters: Array = FluidTankSolver.solve_clusters(typed_configs, true, graph)
	var net_res := HoseNetworkSolver.solve(typed_configs, hose_list)
	var cluster_by_pos: Dictionary = {}
	for cl in tank_clusters:
		for blk in cl.blocks:
			cluster_by_pos[blk.position] = cl
	var connected: Array = []
	for route in net_res.fluid_routes:
		if route.port_type != PartPortSpec.PortType.FLUID_FUEL: continue
		var ca = cluster_by_pos.get(route.from_config.position, null)
		var cb = cluster_by_pos.get(route.to_config.position, null)
		var eng_a: bool = (route.from_config.part_type in [370, 371, 372]) or (PartPortSpec.get_motor_family(route.from_config.part_type) in [2, 3, 4])
		var eng_b: bool = (route.to_config.part_type in [370, 371, 372]) or (PartPortSpec.get_motor_family(route.to_config.part_type) in [2, 3, 4])
		if ca != null and ca.fluid_type == "fuel" and eng_b and not connected.has(ca):
			connected.append(ca)
		elif cb != null and cb.fluid_type == "fuel" and eng_a and not connected.has(cb):
			connected.append(cb)
	var has_combustion: bool = (powertrain_res.dominant_motor_family in [2, 3, 4])
	if not has_combustion:
		for tc in typed_configs:
			if tc.part_type in [370, 371, 372, 373, 374] or (PartPortSpec.get_motor_family(tc.part_type) in [2, 3, 4]):
				has_combustion = true
				break
	var enabled: bool = bool(graph.get("fuel_consumption_enabled")) if (graph != null and "fuel_consumption_enabled" in graph) else false
	return { "enabled": enabled, "clusters": connected, "has_combustion": has_combustion }

static func build_chain_and_track_visuals(chassis: RigidBody3D, ctrl: Node, typed_configs: Array[PartConfig], wheels: Array[PartConfig], powertrain_res, centroid: Vector3, micro_cell_size: float, graph: Node) -> Array[Node3D]:
	var visuals: Array[Node3D] = []
	for link in powertrain_res.chain_links:
		var lp_a: Vector3 = (Vector3(link.sprocket_a.position) - centroid) * micro_cell_size
		var lp_b: Vector3 = (Vector3(link.sprocket_b.position) - centroid) * micro_cell_size
		var c_vis := ChainMeshBuilder.build_chain_visual(lp_a, lp_b, Vector3(PartConfig.get_direction_vector(link.sprocket_a.direction)), float(maxi(1, PartData.get_gear_radius(link.sprocket_a.part_type))) * micro_cell_size * 0.85, float(powertrain_res.gear_speeds.get(link.sprocket_a, 1.0)))
		chassis.add_child(c_vis)
		visuals.append(c_vis)

	var has_tracks := false
	var track_wheels_by_x: Dictionary = {}
	for c in typed_configs:
		if PartData.is_tank_track_part(c.part_type): has_tracks = true
		if c.part_type == 152:
			if not track_wheels_by_x.has(c.position.x): track_wheels_by_x[c.position.x] = []
			track_wheels_by_x[c.position.x].append(c)
	if has_tracks and "skid_steering_enabled" in ctrl:
		ctrl.skid_steering_enabled = true
	if graph != null and "track_links" in graph and not graph.track_links.is_empty():
		if "skid_steering_enabled" in ctrl: ctrl.skid_steering_enabled = true
		for tpair in graph.track_links:
			if not (tpair is Dictionary): continue
			var wa: PartConfig = null
			var wb: PartConfig = null
			for w_cfg in wheels:
				if w_cfg.position == tpair.get("a", Vector3i.ZERO): wa = w_cfg
				elif w_cfg.position == tpair.get("b", Vector3i.ZERO): wb = w_cfg
			if wa != null and wb != null:
				var tv := ChainMeshBuilder.build_tank_track_visual((Vector3(wa.position) - centroid) * micro_cell_size, (Vector3(wb.position) - centroid) * micro_cell_size, Vector3(PartConfig.get_direction_vector(wa.direction)), PartData.get_wheel_radius(wa.part_type, wa.length_in_voxels), 1.0)
				chassis.add_child(tv)
				visuals.append(tv)
	for xk in track_wheels_by_x.keys():
		var side: Array = track_wheels_by_x[xk]
		if side.size() >= 2:
			var w_min: PartConfig = side[0]
			var w_max: PartConfig = side[0]
			for sw in side:
				if sw.position.z < w_min.position.z: w_min = sw
				if sw.position.z > w_max.position.z: w_max = sw
			var tv := ChainMeshBuilder.build_tank_track_visual((Vector3(w_min.position) - centroid) * micro_cell_size, (Vector3(w_max.position) - centroid) * micro_cell_size, Vector3.RIGHT, PartData.get_wheel_radius(152, w_min.length_in_voxels), 1.0)
			chassis.add_child(tv)
			visuals.append(tv)
	return visuals

static func build_static_hoses(chassis: RigidBody3D, hose_list: Array, centroid: Vector3, cell_size: float, micro_cell_size: float) -> void:
	for h in hose_list:
		if not (h is Dictionary): continue
		var ptype: int = int(h.get("port_type", PartPortSpec.PortType.FLUID_FUEL))
		if ptype == PartPortSpec.PortType.DATA_BUS: continue
		var lp_a: Vector3 = (Vector3(h.get("a", Vector3i.ZERO)) - centroid) * micro_cell_size + Vector3(-cell_size * 0.45, 0.0, 0.0)
		var lp_b: Vector3 = (Vector3(h.get("b", Vector3i.ZERO)) - centroid) * micro_cell_size + Vector3(cell_size * 0.45, 0.0, 0.0)
		chassis.add_child(HoseMeshBuilder.build_hose_visual(lp_a, Vector3.LEFT, lp_b, Vector3.RIGHT, ptype))

static func build_dynamic_data_hoses(vehicle_root: Node3D, hose_list: Array, part_body_map: Dictionary, spawn_pos: Vector3, primary_centroid: Vector3, cell_size: float, micro_cell_size: float) -> Array[Dictionary]:
	var dynamic_hoses: Array[Dictionary] = []
	for h in hose_list:
		if not (h is Dictionary) or int(h.get("port_type", -1)) != PartPortSpec.PortType.DATA_BUS: continue
		var pa: Vector3i = h.get("a", Vector3i.ZERO)
		var pb: Vector3i = h.get("b", Vector3i.ZERO)
		var ia: Dictionary = part_body_map.get(pa, {})
		var ib: Dictionary = part_body_map.get(pb, {})
		var body_a := ia.get("body") as RigidBody3D
		var body_b := ib.get("body") as RigidBody3D
		var la: Vector3 = (ia.get("local_pos", Vector3.ZERO) as Vector3) + Vector3(0.0, cell_size * 0.4, 0.0)
		var lb: Vector3 = (ib.get("local_pos", Vector3.ZERO) as Vector3) + Vector3(0.0, cell_size * 0.4, 0.0)
		if body_a != null and body_a == body_b:
			var sh := HoseMeshBuilder.build_hose_visual(la, Vector3.UP, lb, Vector3.UP, PartPortSpec.PortType.DATA_BUS)
			sh.name = "DataBridgeHose"
			body_a.add_child(sh)
		elif body_a != null and body_b != null:
			var wa: Vector3 = body_a.position + body_a.basis * la
			var wb: Vector3 = body_b.position + body_b.basis * lb
			var dh := HoseMeshBuilder.build_hose_visual(wa, Vector3.UP, wb, Vector3.UP, PartPortSpec.PortType.DATA_BUS)
			dh.name = "DataBridgeHose"
			vehicle_root.add_child(dh)
			dynamic_hoses.append({ "parent": vehicle_root, "node": dh, "body_a": body_a, "local_a": la, "body_b": body_b, "local_b": lb, "port_type": PartPortSpec.PortType.DATA_BUS, "last_a": wa, "last_b": wb })
		else:
			var wa_fb: Vector3 = spawn_pos + (Vector3(pa) - primary_centroid) * micro_cell_size + Vector3(0.0, cell_size * 0.4, 0.0)
			var wb_fb: Vector3 = spawn_pos + (Vector3(pb) - primary_centroid) * micro_cell_size + Vector3(0.0, cell_size * 0.4, 0.0)
			var dh_fb := HoseMeshBuilder.build_hose_visual(wa_fb, Vector3.UP, wb_fb, Vector3.UP, PartPortSpec.PortType.DATA_BUS)
			dh_fb.name = "DataBridgeHose"
			vehicle_root.add_child(dh_fb)
	return dynamic_hoses

static func setup_engine_audio(chassis: RigidBody3D, ctrl: Node, powertrain_res) -> void:
	var synth := EngineAudioSynthScript.new()
	synth.name = "EngineAudioSynth"
	chassis.add_child(synth)
	var phases: Array[float] = [0.0]
	var muffler := false
	if not powertrain_res.modular_assemblies.is_empty():
		phases = powertrain_res.modular_assemblies[0].firing_phases
		muffler = powertrain_res.modular_assemblies[0].has_muffler
	elif powertrain_res.dominant_motor_family == 3:
		phases = [0.0, PI * 0.5, PI, PI * 1.5, 2.0 * PI, 2.5 * PI, 3.0 * PI, 3.5 * PI]
	synth.configure(phases, muffler, powertrain_res.dominant_motor_family == 1)
	if ctrl.has_method("set_audio_synth"):
		ctrl.set_audio_synth(synth)
