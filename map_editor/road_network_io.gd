## road_network_io.gd
## Serialización/deserialización de carreteras, generación de puertas de carrera
## y tapas de intersección para RoadNetworkTool.

class_name RoadNetworkIO
extends RefCounted

const RaceGateBuilderScript = preload("res://map_editor/race_gate_builder.gd")
const RoadRampGeneratorScript = preload("res://map_editor/road_ramp_generator.gd")

static func attach_road_race_gates(road_node: Node3D, curve: Curve3D, road_width: float, closed: bool, road_idx: int = 0) -> void:
	var total_len := curve.get_baked_length()
	if total_len < 2.0:
		return
	var gate_w := road_width + 1.2
	var track_id := "road_%d" % road_idx
	if closed:
		place_gate_on_curve(road_node, curve, total_len, 0.0, "start_finish", gate_w, track_id)
	else:
		place_gate_on_curve(road_node, curve, total_len, minf(2.0, total_len * 0.15), "start", gate_w, track_id)
		place_gate_on_curve(road_node, curve, total_len, maxf(total_len - 2.0, total_len * 0.85), "finish", gate_w, track_id)

static func place_gate_on_curve(road_node: Node3D, curve: Curve3D, total_len: float, offset: float, gate_type: String, gate_w: float, track_id: String = "") -> void:
	var pos := curve.sample_baked(offset)
	var fwd := curve.sample_baked(minf(offset + 0.5, total_len)) - curve.sample_baked(maxf(offset - 0.5, 0.0))
	fwd.y = 0.0
	fwd = Vector3.FORWARD if fwd.length_squared() < 0.0001 else fwd.normalized()
	var gate: Node3D = RaceGateBuilderScript.build_gate(gate_type, gate_w, 4.6, 0.16, track_id, true)
	gate.position = pos
	gate.basis = Basis.looking_at(fwd, Vector3.UP)
	road_node.add_child(gate)

static func spawn_junction_cap(parent_node: Node3D, pos: Vector3) -> StaticBody3D:
	var cap := StaticBody3D.new()
	cap.name = "RoadJunctionCap"
	cap.add_to_group("road")
	cap.set_meta("surface_type", "asphalt")
	cap.set_meta("friction", 1.05)
	cap.position = pos + Vector3(0.0, 0.117, 0.0)

	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 4.25
	cyl.bottom_radius = 4.50
	cyl.height = 0.155
	cyl.radial_segments = 24
	mi.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.20, 0.20, 0.22)
	mat.roughness = 0.85
	mi.material_override = mat
	cap.add_child(mi)

	var cs := CollisionShape3D.new()
	var col_cyl := CylinderShape3D.new()
	col_cyl.radius = 4.25
	col_cyl.height = 0.155
	cs.shape = col_cyl
	cap.add_child(cs)
	parent_node.add_child(cap)
	return cap

static func serialize_roads(completed_roads: Array, current_road: Dictionary, default_use_v3: bool) -> Array:
	var out: Array = []
	var all_r := completed_roads.duplicate()
	if (current_road.get("waypoints", []) as Array).size() >= 2:
		all_r.append(current_road)
	for r in all_r:
		var wp_arr: Array = []
		for p: Vector3 in r["waypoints"]:
			wp_arr.append({"x": p.x, "y": p.y, "z": p.z})
		out.append({
			"waypoints": wp_arr,
			"closed": r["closed"],
			"preset": int(r.get("preset", 0)),
			"use_v3": bool(r.get("use_v3", default_use_v3)),
			"shoulder_width": float(r.get("shoulder_width", 1.0)),
			"ramp_mode": int(r.get("ramp_mode", RoadRampGeneratorScript.RampMode.DIRECT)),
			"race_gates": bool(r.get("race_gates", false)),
		})
	return out

static func deserialize_roads(roads_data: Array, presets: Array, default_use_v3: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for r in roads_data:
		if r is Dictionary and r.has("waypoints"):
			var wps: Array[Vector3] = []
			for wp in r["waypoints"]:
				wps.append(Vector3(float(wp.get("x", 0.0)), float(wp.get("y", 0.0)), float(wp.get("z", 0.0))))
			if wps.size() >= 2:
				var p_idx := clampi(int(r.get("preset", 0)), 0, presets.size() - 1)
				var def_sh: float = float(presets[p_idx]["shoulder_width"])
				result.append({
					"waypoints": wps,
					"closed": bool(r.get("closed", false)),
					"preset": p_idx,
					"use_v3": bool(r.get("use_v3", default_use_v3)),
					"shoulder_width": float(r.get("shoulder_width", def_sh)),
					"ramp_mode": int(r.get("ramp_mode", RoadRampGeneratorScript.RampMode.DIRECT)),
					"race_gates": bool(r.get("race_gates", false)),
				})
	return result
