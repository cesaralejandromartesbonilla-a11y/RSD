#==============================================================================
# Archivo: res://map_editor/road_network_tool.gd
# Descripción: Gestor de red vial modular para la herramienta Road Tool (Fase 7.5).
#              Soporta colocación de RoadNodes, snap de proximidad (<4.0m),
#              empalmes automáticos T/X con relleno asfáltico y serialización .rsdmap.
#==============================================================================
class_name RoadNetworkTool
extends RefCounted

const InertialRoadGeneratorScript = preload("res://map_editor/inertial_road_generator.gd")
const RoadMeshBuilderScript = preload("res://map_editor/road_mesh_builder.gd")

const JUNCTION_SNAP_DISTANCE: float = 4.0

var completed_roads: Array[Dictionary] = []    ## [{"waypoints": Array[Vector3], "closed": bool}]
var current_waypoints: Array[Vector3] = []
var current_closed: bool = false
var last_road_result = null

var _roads_container: Node3D = null

## Busca si existe un RoadNode cercano (< 4.0m) para empalmar en T/X o cerrar circuito.
func find_snap_target(world_pos: Vector3) -> Dictionary:
	var best_pos := world_pos
	var best_dist := JUNCTION_SNAP_DISTANCE
	var found := false
	var is_self_loop := false

	for road in completed_roads:
		var wps: Array = road["waypoints"]
		for wp: Vector3 in wps:
			var d := Vector2(wp.x - world_pos.x, wp.z - world_pos.z).length()
			if d < best_dist:
				best_dist = d
				best_pos = wp
				found = true
				is_self_loop = false

	# Verificar si cierra sobre el primer nodo de la vía actual
	if current_waypoints.size() >= 3:
		var first_wp := current_waypoints[0]
		var d_loop := Vector2(first_wp.x - world_pos.x, first_wp.z - world_pos.z).length()
		if d_loop < best_dist:
			best_dist = d_loop
			best_pos = first_wp
			found = true
			is_self_loop = true

	return {"snapped": found, "pos": best_pos, "closes_loop": is_self_loop}

## Añade un nodo RoadNode al trazado activo, aplicando snap de intersección si procede.
func add_waypoint(world_pos: Vector3) -> Dictionary:
	var snap := find_snap_target(world_pos)
	if snap["snapped"] and snap["closes_loop"]:
		current_closed = true
		return {"added": true, "closed": true, "snapped_junction": false, "pos": snap["pos"]}

	var target_pos: Vector3 = snap["pos"] if snap["snapped"] else world_pos
	if not current_waypoints.is_empty() and (target_pos - current_waypoints[-1]).length() < 2.0:
		return {"added": false, "closed": false, "snapped_junction": false, "pos": target_pos}

	current_waypoints.append(target_pos)
	current_closed = false
	return {"added": true, "closed": false, "snapped_junction": snap["snapped"], "pos": target_pos}

func undo_last_waypoint() -> bool:
	if not current_waypoints.is_empty():
		current_waypoints.pop_back()
		current_closed = false
		return true
	if not completed_roads.is_empty():
		var prev: Dictionary = completed_roads.pop_back()
		current_waypoints = prev["waypoints"].duplicate()
		current_closed = prev["closed"]
		return true
	return false

func finish_current_road() -> bool:
	if current_waypoints.size() < 2:
		return false
	completed_roads.append({"waypoints": current_waypoints.duplicate(), "closed": current_closed})
	current_waypoints.clear()
	current_closed = false
	return true

func clear_all() -> void:
	completed_roads.clear()
	current_waypoints.clear()
	current_closed = false
	last_road_result = null
	if _roads_container and is_instance_valid(_roads_container):
		for ch in _roads_container.get_children():
			_roads_container.remove_child(ch)
			ch.queue_free()

func has_any_road() -> bool:
	return (not completed_roads.is_empty()) or current_waypoints.size() >= 2

## Reconstruye las mallas 3D, nodos de colisión y tapas de intersección T/X en world_root.
func rebuild_network(world_root: Node3D) -> Array[Curve3D]:
	if _roads_container == null or not is_instance_valid(_roads_container):
		_roads_container = Node3D.new()
		_roads_container.name = "RoadNetworkContainer"
		world_root.add_child(_roads_container)
	elif _roads_container.get_parent() != world_root:
		if _roads_container.get_parent():
			_roads_container.get_parent().remove_child(_roads_container)
		world_root.add_child(_roads_container)

	for ch in _roads_container.get_children():
		_roads_container.remove_child(ch)
		ch.queue_free()

	var all_curves: Array[Curve3D] = []
	var roads_to_build: Array[Dictionary] = completed_roads.duplicate()
	if current_waypoints.size() >= 2:
		roads_to_build.append({"waypoints": current_waypoints, "closed": current_closed})

	var node_hit_counts: Dictionary = {}
	for r_idx in range(roads_to_build.size()):
		var r_info: Dictionary = roads_to_build[r_idx]
		var wps: Array[Vector3] = []
		for p in r_info["waypoints"]:
			wps.append(p)
			var key := Vector2i(roundi(p.x * 0.5), roundi(p.z * 0.5))
			node_hit_counts[key] = {"count": node_hit_counts.get(key, {}).get("count", 0) + 1, "pos": p}

		var res = InertialRoadGeneratorScript.generate_road(wps, r_info["closed"])
		if r_idx == roads_to_build.size() - 1:
			last_road_result = res
		if res.success and res.curve:
			all_curves.append(res.curve)
			var road_node := RoadMeshBuilderScript.build_road_node(res.curve, {"closed_loop": r_info["closed"]})
			road_node.name = "RoadSegment_%d" % r_idx
			_roads_container.add_child(road_node)

	# Generar empalmes procedurales T/X en nodos compartidos por >= 2 tramos
	for j_info: Dictionary in node_hit_counts.values():
		if j_info["count"] >= 2:
			_spawn_junction_cap(_roads_container, j_info["pos"])

	return all_curves

func _spawn_junction_cap(parent_node: Node3D, pos: Vector3) -> void:
	var cap := StaticBody3D.new()
	cap.name = "RoadJunctionCap"
	cap.add_to_group("road")
	cap.set_meta("surface_type", "asphalt")
	cap.set_meta("friction", 1.05)
	# Desfase +0.002m sobre la cota de asfalto para evitar Z-fighting con tramos salientes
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

func serialize_roads() -> Array:
	var out: Array = []
	var all_r := completed_roads.duplicate()
	if current_waypoints.size() >= 2:
		all_r.append({"waypoints": current_waypoints, "closed": current_closed})
	for r in all_r:
		var wp_arr: Array = []
		for p: Vector3 in r["waypoints"]:
			wp_arr.append({"x": p.x, "y": p.y, "z": p.z})
		out.append({"waypoints": wp_arr, "closed": r["closed"]})
	return out

func deserialize_roads(roads_data: Array) -> void:
	completed_roads.clear()
	current_waypoints.clear()
	current_closed = false
	for r in roads_data:
		if r is Dictionary and r.has("waypoints"):
			var wps: Array[Vector3] = []
			for wp in r["waypoints"]:
				wps.append(Vector3(float(wp.get("x", 0.0)), float(wp.get("y", 0.0)), float(wp.get("z", 0.0))))
			if wps.size() >= 2:
				completed_roads.append({"waypoints": wps, "closed": bool(r.get("closed", false))})
