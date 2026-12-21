## drive_visual_sync.gd
## Sincronización visual y actuadores auxiliares del tren motriz:
##   • Rotación de engranajes y ejes
##   • Cadenas, pistones de motor y síntesis de audio
##   • Articulación de suspensiones (4 brazos + giro del cardán)
##   • Actuadores lineales telescópicos (fuerza PD + malla)
##   • Mangueras DATA_BUS dinámicas entre islas móviles

class_name DriveVisualSync
extends RefCounted

const ChainMeshBuilder = preload("res://core/meshes/chain_mesh_builder.gd")
const SuspensionMeshBuilder = preload("res://core/meshes/suspension_mesh_builder.gd")
const HoseMeshBuilder = preload("res://core/meshes/hose_mesh_builder.gd")

static func update_powertrain_visuals(
	delta: float,
	current_rpm: float,
	crank_angle_rad: float,
	throttle: float,
	fwd_speed: float,
	gear_rotators: Array[Dictionary],
	chain_visuals: Array[Node3D],
	piston_animators: Array[Dictionary],
	suspension_animators: Array[Dictionary],
	chassis: RigidBody3D,
	audio_synth: Node
) -> float:
	var throttle_abs: float = absf(throttle)
	var engine_rad_s: float = (current_rpm / 60.0) * TAU
	var rot_sign: float = signf(throttle) if throttle_abs > 0.05 else (1.0 if fwd_speed >= -0.1 else -1.0)

	# 1. Engranajes y ejes
	if not gear_rotators.is_empty():
		for entry in gear_rotators:
			var rot_node: Node3D = entry.get("node")
			var mult: float = float(entry.get("speed_mult", 0.0))
			if absf(mult) < 0.001:
				continue
			if rot_node != null and is_instance_valid(rot_node):
				rot_node.rotate_y(mult * engine_rad_s * rot_sign * delta)

	# 2. Cigüeñal, cadenas, audio y pistones de motor
	var d_crank_step: float = engine_rad_s * delta
	var next_crank: float = fmod(crank_angle_rad + d_crank_step, 4.0 * PI)
	for cv in chain_visuals:
		if cv != null and is_instance_valid(cv):
			ChainMeshBuilder.update_chain_visual(cv, d_crank_step)
	if audio_synth != null and is_instance_valid(audio_synth):
		audio_synth.set("rpm", current_rpm)
		audio_synth.set("throttle", throttle_abs)
	for p_entry in piston_animators:
		var p_node: Node3D = p_entry.get("node")
		if p_node != null and is_instance_valid(p_node):
			var phase: float = float(p_entry.get("phase", 0.0))
			var stroke: float = float(p_entry.get("stroke", 0.07))
			p_node.position.y = sin(next_crank + phase) * stroke

	# 3. Articulación física de suspensiones (4 brazos + cardán)
	if chassis != null and is_instance_valid(chassis) and chassis.is_inside_tree():
		for s_entry in suspension_animators:
			var s_vis: Node3D = s_entry.get("vis")
			var wb: RigidBody3D = s_entry.get("wheel")
			if s_vis != null and is_instance_valid(s_vis) and wb != null and is_instance_valid(wb):
				var cur_y: float = chassis.to_local(wb.global_position).y
				var dy: float = cur_y - float(s_entry.get("rest_y", cur_y))
				var outer_pz: bool = bool(s_entry.get("outer_is_pos_z", true))
				SuspensionMeshBuilder.set_suspension_compression(s_vis, dy, true, outer_pz)
				var cardan: Node3D = s_entry.get("cardan")
				if cardan != null and is_instance_valid(cardan):
					cardan.rotate_z(float(s_entry.get("speed_mult", 1.0)) * engine_rad_s * rot_sign * delta)

	return next_crank

static func update_piston_actuators(
	delta: float,
	piston_actuators: Array[Dictionary],
	chassis: RigidBody3D,
	piston_override_cmd: float,
	control_override_active: bool
) -> void:
	for pa in piston_actuators:
		var pj := pa.get("joint") as Generic6DOFJoint3D
		var phead: RigidBody3D = pa.get("head")
		var pvis: Node3D = pa.get("vis")
		if pj == null or not is_instance_valid(pj) or phead == null or not is_instance_valid(phead):
			continue
		var cmd: float = piston_override_cmd
		if absf(cmd) < 0.01 and not control_override_active:
			var ext_k: int = int(pa.get("extend_code", KEY_E))
			var ret_k: int = int(pa.get("retract_code", KEY_Q))
			if ext_k != 0 and Input.is_physical_key_pressed(ext_k):
				cmd += 1.0
			if ret_k != 0 and Input.is_physical_key_pressed(ret_k):
				cmd -= 1.0
		var max_stroke: float = float(pa.get("stroke", 0.5))
		var spd: float = float(pa.get("speed", 1.1))
		var tgt_ext: float = clampf(float(pa.get("target_ext", 0.0)) + cmd * spd * delta, 0.0, max_stroke)
		pa["target_ext"] = tgt_ext

		if pvis != null and pvis.is_inside_tree():
			var bmount: RigidBody3D = pa.get("base_mount") as RigidBody3D
			var anchor_b: RigidBody3D = pa.get("anchor") as RigidBody3D
			if bmount != null and is_instance_valid(bmount) and bmount.is_inside_tree():
				pvis.global_transform.basis = bmount.global_transform.basis
			var cur_ext: float = pvis.to_local(phead.global_position).y
			var axis_world: Vector3 = pvis.global_transform.basis.y.normalized()
			var anchor_vel: Vector3 = anchor_b.linear_velocity if (anchor_b != null and is_instance_valid(anchor_b)) else chassis.linear_velocity
			var rel_vel: float = (phead.linear_velocity - anchor_vel).dot(axis_world)
			var force_limit: float = float(pa.get("force", 2000.0))
			var pd_force: float = clampf((tgt_ext - cur_ext) * 3200.0 - rel_vel * 180.0, -force_limit, force_limit)
			phead.apply_central_force(axis_world * pd_force)
			if anchor_b != null and is_instance_valid(anchor_b):
				anchor_b.apply_central_force(-axis_world * pd_force)
			else:
				chassis.apply_central_force(-axis_world * pd_force)

			SuspensionMeshBuilder.update_telescopic_piston(pvis, clampf(cur_ext, 0.0, max_stroke), float(pa.get("base_rod_y", 0.08)))

static func update_dynamic_hoses(dynamic_hoses: Array[Dictionary]) -> void:
	for dh in dynamic_hoses:
		var ba := dh.get("body_a") as RigidBody3D
		var bb := dh.get("body_b") as RigidBody3D
		var parent_n := dh.get("parent") as Node3D
		if ba == null or bb == null or parent_n == null:
			continue
		if not is_instance_valid(ba) or not is_instance_valid(bb) or not is_instance_valid(parent_n):
			continue
		if not ba.is_inside_tree() or not bb.is_inside_tree():
			continue
		var wa: Vector3 = ba.global_transform * (dh.get("local_a", Vector3.ZERO) as Vector3)
		var wb: Vector3 = bb.global_transform * (dh.get("local_b", Vector3.ZERO) as Vector3)
		var la: Vector3 = dh.get("last_a", Vector3.INF)
		var lb: Vector3 = dh.get("last_b", Vector3.INF)
		if wa.distance_squared_to(la) > 0.0025 or wb.distance_squared_to(lb) > 0.0025:
			var old_n := dh.get("node") as Node3D
			if old_n != null and is_instance_valid(old_n):
				old_n.queue_free()
			var new_n := HoseMeshBuilder.build_hose_visual(wa, Vector3.UP, wb, Vector3.UP, int(dh.get("port_type", 6)))
			new_n.name = "DataBridgeHose"
			parent_n.add_child(new_n)
			dh["node"] = new_n
			dh["last_a"] = wa
			dh["last_b"] = wb
