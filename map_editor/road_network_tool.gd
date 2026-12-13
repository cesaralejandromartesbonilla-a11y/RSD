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
const RoadV3BuilderScript = preload("res://map_editor/road_v3_builder.gd")
const RoadBridgeBuilderScript = preload("res://map_editor/road_bridge_builder.gd")
const RoadRampGeneratorScript = preload("res://map_editor/road_ramp_generator.gd")
const RoadTunnelBuilderScript = preload("res://map_editor/road_tunnel_builder.gd")
const RoadStructuresScript = preload("res://map_editor/road_structures.gd")
const RaceGateBuilderScript = preload("res://map_editor/race_gate_builder.gd")

const JUNCTION_SNAP_DISTANCE: float = 4.0

enum RoadPreset { HIGHWAY = 0, ASPHALT = 1, RALLY_DIRT = 2 }

const ROAD_PRESETS: Array[Dictionary] = [
	{
		"id": "highway",
		"name": "🛣️ Autopista",
		"road_width": 11.0,
		"road_half_width": 5.5,
		"plan_min_radius": 45.0,
		"surface_type": "asphalt",
		"friction": 1.05,
		"build_rails": true,
		"has_curbs": true,
		"shoulder_width": 2.0,
		"banked_total_width": 15.0,
	},
	{
		"id": "asphalt",
		"name": "🛤️ Asfaltada",
		"road_width": 7.0,
		"road_half_width": 3.5,
		"plan_min_radius": 25.0,
		"surface_type": "asphalt",
		"friction": 1.05,
		"build_rails": true,
		"has_curbs": true,
		"shoulder_width": 1.0,
		"banked_total_width": 12.0,
	},
	{
		"id": "rally_dirt",
		"name": "🏜️ Pista Rally",
		"road_width": 6.5,
		"road_half_width": 3.25,
		"plan_min_radius": 18.0,
		"surface_type": "dirt",
		"friction": 0.65,
		"build_rails": false,
		"has_curbs": false,
		"shoulder_width": 0.6,
		"banked_total_width": 9.0,
	},
]

var use_v3_road: bool = true
var current_use_v3: bool = true
var active_preset: int = RoadPreset.ASPHALT
var current_preset: int = RoadPreset.ASPHALT
var current_shoulder_width: float = 1.0
var active_ramp_mode: int = RoadRampGeneratorScript.RampMode.DIRECT
var current_ramp_mode: int = RoadRampGeneratorScript.RampMode.DIRECT
var auto_race_gates: bool = false
var current_race_gates: bool = false

## Parametros del generador V3 (escala sandbox). Con banked_enabled las curvas cerradas
## se parten en escalones por velocidad; accordion_enabled pliega los que sobran.
## Cualquier clave que quites usa el valor por defecto de road_v3_builder.gd.
var v3_cfg: Dictionary = {
	"banked_enabled": true,
	"accordion_enabled": true,
	"design_speed_kmh": 130.0,
	"tier_speeds_kmh": [40.0, 85.0, 140.0],
	"friction_design": 0.75,        # el peralte solo cubre lo que la friccion NO da
	"banked_radius_m": 160.0,       # solo curvas con radio menor a esto pueden llevar peralte
	"banked_total_width": 12.0,     # ancho total de los escalones juntos
	"banked_blend_m": 30.0,
	"smooth_curv_m": 14.0,
	"tier_max_bank_deg": 32.0,      # tope en curvas amplias y rapidas
	"tier_cap_small_deg": 8.0,      # tope en curvas cerradas (zonas lentas)
	"cap_radius_lo": 30.0,          # radio donde el tope vale tier_cap_small_deg
	"cap_radius_hi": 120.0,         # radio donde el tope llega a tier_max_bank_deg
	"tier_substeps": 3,             # sub-escalones por escalon (rampa, no muro)
	"shoulder_width": 1.0,          # extension de la cuneta/arcen (m)
	"auto_climb": true,             # si el desnivel pide mas pendiente, alarga el trazado (quiebre/espiral)
	"grade_limit": 0.14,            # pendiente maxima impuesta (14 %)
}
var completed_roads: Array[Dictionary] = []    ## [{"waypoints": Array[Vector3], "closed": bool}]
var current_waypoints: Array[Vector3] = []
var current_closed: bool = false
var last_road_result = null

var _roads_container: Node3D = null
var _segment_cache: Dictionary = {} # sig -> { "node": Node3D, "curve": Curve3D, "res": RefCounted }
var _junction_caps: Array[Node3D] = []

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

	if current_ramp_mode == RoadRampGeneratorScript.RampMode.SWITCHBACK and not current_waypoints.is_empty() and not snap["snapped"]:
		var min_r: float = float(ROAD_PRESETS[clampi(current_preset, 0, ROAD_PRESETS.size() - 1)]["plan_min_radius"])
		var sw_pts: Array[Vector3] = RoadRampGeneratorScript.generate_switchback_waypoints(current_waypoints[-1], target_pos, 0.14, maxf(28.0, min_r * 1.15))
		for sp in sw_pts:
			current_waypoints.append(sp)
	else:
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

func set_use_v3_road(enabled: bool) -> void:
	use_v3_road = enabled
	current_use_v3 = enabled

func set_active_ramp_mode(mode_idx: int) -> void:
	active_ramp_mode = clampi(mode_idx, 0, RoadRampGeneratorScript.RAMP_MODE_LABELS.size() - 1)
	current_ramp_mode = active_ramp_mode

func set_auto_race_gates(enabled: bool) -> void:
	auto_race_gates = enabled
	current_race_gates = enabled

func set_active_preset(preset_idx: int) -> void:
	active_preset = clampi(preset_idx, 0, ROAD_PRESETS.size() - 1)
	current_preset = active_preset
	current_shoulder_width = float(ROAD_PRESETS[active_preset]["shoulder_width"])
	v3_cfg["shoulder_width"] = current_shoulder_width

func get_preset_cfg(preset_idx: int, shoulder_override: float = -1.0) -> Dictionary:
	var idx := clampi(preset_idx, 0, ROAD_PRESETS.size() - 1)
	var p: Dictionary = ROAD_PRESETS[idx]
	var cfg: Dictionary = v3_cfg.duplicate(true)
	for k in ["road_width", "road_half_width", "plan_min_radius", "surface_type", "friction", "build_rails", "has_curbs", "shoulder_width", "banked_total_width"]:
		cfg[k] = p[k]
	if shoulder_override >= 0.0:
		cfg["shoulder_width"] = shoulder_override
	return cfg

func finish_current_road() -> bool:
	if current_waypoints.size() < 2:
		return false
	completed_roads.append({
		"waypoints": current_waypoints.duplicate(),
		"closed": current_closed,
		"preset": current_preset,
		"use_v3": current_use_v3,
		"shoulder_width": current_shoulder_width,
		"ramp_mode": current_ramp_mode,
		"race_gates": current_race_gates,
	})
	current_waypoints.clear()
	current_closed = false
	current_preset = active_preset
	current_use_v3 = use_v3_road
	current_ramp_mode = active_ramp_mode
	current_race_gates = auto_race_gates
	return true

func get_node_pos(road_idx: int, node_idx: int) -> Vector3:
	if road_idx == -1 and node_idx >= 0 and node_idx < current_waypoints.size():
		return current_waypoints[node_idx]
	if road_idx >= 0 and road_idx < completed_roads.size():
		var wps: Array = completed_roads[road_idx]["waypoints"]
		if node_idx >= 0 and node_idx < wps.size():
			return Vector3(wps[node_idx])
	return Vector3.ZERO

func insert_node_after(road_idx: int, node_idx: int, pos: Vector3) -> bool:
	if road_idx == -1 and node_idx >= 0 and node_idx < current_waypoints.size():
		current_waypoints.insert(node_idx + 1, pos)
		return true
	if road_idx >= 0 and road_idx < completed_roads.size():
		var wps: Array = completed_roads[road_idx]["waypoints"]
		if node_idx >= 0 and node_idx < wps.size():
			wps.insert(node_idx + 1, pos)
			return true
	return false

func clone_nodes_as_road(selected: Array[Dictionary], offset: Vector3 = Vector3(12.0, 0.0, 12.0), mirror_x: bool = false) -> int:
	if selected.size() < 2:
		return -1
	var grouped: Dictionary = {}
	for s in selected:
		var r_idx := int(s["road_idx"])
		if not grouped.has(r_idx):
			grouped[r_idx] = []
		grouped[r_idx].append(int(s["node_idx"]))
	var best_r := -99
	var best_indices: Array = []
	for r_k in grouped.keys():
		var arr: Array = grouped[r_k]
		if arr.size() > best_indices.size():
			best_indices = arr
			best_r = int(r_k)
	if best_indices.size() < 2:
		return -1
	best_indices.sort()
	var wps: Array[Vector3] = []
	for ni_v in best_indices:
		var p := get_node_pos(best_r, int(ni_v))
		wps.append(Vector3(-p.x, p.y, p.z) if mirror_x else (p + offset))
	var src_r: Dictionary = completed_roads[best_r] if best_r >= 0 and best_r < completed_roads.size() else {}
	completed_roads.append({
		"waypoints": wps,
		"closed": bool(src_r.get("closed", current_closed)) and best_indices.size() == (src_r.get("waypoints", current_waypoints) as Array).size(),
		"preset": int(src_r.get("preset", current_preset)),
		"use_v3": bool(src_r.get("use_v3", current_use_v3)),
		"shoulder_width": float(src_r.get("shoulder_width", current_shoulder_width)),
		"ramp_mode": int(src_r.get("ramp_mode", current_ramp_mode)),
		"race_gates": bool(src_r.get("race_gates", current_race_gates)),
	})
	return completed_roads.size() - 1

func find_nearest_node(world_pos: Vector3, max_dist: float = JUNCTION_SNAP_DISTANCE) -> Dictionary:
	var best_dist: float = max_dist
	var best_road: int = -2
	var best_node: int = -1
	var best_pos: Vector3 = Vector3.ZERO

	for ni in range(current_waypoints.size()):
		var wp: Vector3 = current_waypoints[ni]
		var d := Vector2(wp.x - world_pos.x, wp.z - world_pos.z).length()
		if d < best_dist:
			best_dist = d
			best_road = -1
			best_node = ni
			best_pos = wp

	for ri in range(completed_roads.size()):
		var wps: Array = completed_roads[ri]["waypoints"]
		for ni in range(wps.size()):
			var wp: Vector3 = wps[ni]
			var d := Vector2(wp.x - world_pos.x, wp.z - world_pos.z).length()
			if d < best_dist:
				best_dist = d
				best_road = ri
				best_node = ni
				best_pos = wp

	if best_node >= 0:
		return { "found": true, "road_idx": best_road, "node_idx": best_node, "pos": best_pos, "dist": best_dist }
	return { "found": false, "road_idx": -2, "node_idx": -1, "pos": Vector3.ZERO, "dist": INF }

func get_all_node_positions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ni in range(current_waypoints.size()):
		out.append({ "road_idx": -1, "node_idx": ni, "pos": current_waypoints[ni] })
	for ri in range(completed_roads.size()):
		var wps: Array = completed_roads[ri]["waypoints"]
		for ni in range(wps.size()):
			out.append({ "road_idx": ri, "node_idx": ni, "pos": wps[ni] })
	return out

func move_node(road_idx: int, node_idx: int, new_pos: Vector3) -> bool:
	if road_idx == -1:
		if node_idx >= 0 and node_idx < current_waypoints.size():
			current_waypoints[node_idx] = new_pos
			return true
		return false
	if road_idx >= 0 and road_idx < completed_roads.size():
		var wps: Array = completed_roads[road_idx]["waypoints"]
		if node_idx >= 0 and node_idx < wps.size():
			wps[node_idx] = new_pos
			return true
	return false

func elevate_node(road_idx: int, node_idx: int, delta_y: float) -> bool:
	if road_idx == -1:
		if node_idx >= 0 and node_idx < current_waypoints.size():
			var p: Vector3 = current_waypoints[node_idx]
			p.y = clampf(p.y + delta_y, -12.0, 64.0)
			current_waypoints[node_idx] = p
			return true
		return false
	if road_idx >= 0 and road_idx < completed_roads.size():
		var wps: Array = completed_roads[road_idx]["waypoints"]
		if node_idx >= 0 and node_idx < wps.size():
			var p: Vector3 = wps[node_idx]
			p.y = clampf(p.y + delta_y, -12.0, 64.0)
			wps[node_idx] = p
			return true
	return false

func delete_node(road_idx: int, node_idx: int) -> bool:
	if road_idx == -1:
		if node_idx >= 0 and node_idx < current_waypoints.size():
			current_waypoints.remove_at(node_idx)
			if current_waypoints.size() < 3:
				current_closed = false
			return true
		return false
	if road_idx >= 0 and road_idx < completed_roads.size():
		var wps: Array = completed_roads[road_idx]["waypoints"]
		if node_idx >= 0 and node_idx < wps.size():
			if wps.size() <= 2:
				completed_roads.remove_at(road_idx)
			else:
				wps.remove_at(node_idx)
				if wps.size() < 3:
					completed_roads[road_idx]["closed"] = false
			return true
	return false

func delete_road(road_idx: int) -> bool:
	if road_idx == -1:
		if not current_waypoints.is_empty():
			current_waypoints.clear()
			current_closed = false
			return true
		return false
	if road_idx >= 0 and road_idx < completed_roads.size():
		completed_roads.remove_at(road_idx)
		return true
	return false

func clear_all() -> void:
	completed_roads.clear()
	current_waypoints.clear()
	current_closed = false
	last_road_result = null
	_segment_cache.clear()
	_junction_caps.clear()
	if _roads_container and is_instance_valid(_roads_container):
		for ch in _roads_container.get_children():
			_roads_container.remove_child(ch)
			ch.queue_free()

func has_any_road() -> bool:
	return (not completed_roads.is_empty()) or current_waypoints.size() >= 2

func capture_snapshot() -> Dictionary:
	var comp: Array[Dictionary] = []
	for r in completed_roads:
		comp.append({
			"waypoints": r["waypoints"].duplicate(),
			"closed": r["closed"],
			"preset": int(r.get("preset", RoadPreset.ASPHALT)),
			"use_v3": bool(r.get("use_v3", use_v3_road)),
			"shoulder_width": float(r.get("shoulder_width", 1.0)),
			"ramp_mode": int(r.get("ramp_mode", RoadRampGeneratorScript.RampMode.DIRECT)),
			"race_gates": bool(r.get("race_gates", false)),
		})
	return {
		"completed": comp,
		"current": current_waypoints.duplicate(),
		"closed": current_closed,
		"current_preset": current_preset,
		"current_use_v3": current_use_v3,
		"current_shoulder_width": current_shoulder_width,
		"current_ramp_mode": current_ramp_mode,
		"current_race_gates": current_race_gates,
	}

func restore_snapshot(snap: Dictionary) -> void:
	completed_roads.clear()
	for r in snap.get("completed", []):
		completed_roads.append({
			"waypoints": r["waypoints"].duplicate(),
			"closed": r["closed"],
			"preset": int(r.get("preset", RoadPreset.ASPHALT)),
			"use_v3": bool(r.get("use_v3", use_v3_road)),
			"shoulder_width": float(r.get("shoulder_width", 1.0)),
			"ramp_mode": int(r.get("ramp_mode", RoadRampGeneratorScript.RampMode.DIRECT)),
			"race_gates": bool(r.get("race_gates", false)),
		})
	current_waypoints = snap.get("current", []).duplicate()
	current_closed = bool(snap.get("closed", false))
	current_preset = int(snap.get("current_preset", active_preset))
	current_use_v3 = bool(snap.get("current_use_v3", use_v3_road))
	current_shoulder_width = float(snap.get("current_shoulder_width", current_shoulder_width))
	current_ramp_mode = int(snap.get("current_ramp_mode", active_ramp_mode))
	current_race_gates = bool(snap.get("current_race_gates", auto_race_gates))

## Reconstruye las mallas 3D, nodos de colisión y tapas de intersección T/X en world_root.
func rebuild_network(world_root: Node3D, ground_height_fn: Callable = Callable(), tunnel_carve_fn: Callable = Callable()) -> Array[Curve3D]:
	if _roads_container == null or not is_instance_valid(_roads_container):
		_roads_container = Node3D.new()
		_roads_container.name = "RoadNetworkContainer"
		world_root.add_child(_roads_container)
	elif _roads_container.get_parent() != world_root:
		if _roads_container.get_parent():
			_roads_container.get_parent().remove_child(_roads_container)
		world_root.add_child(_roads_container)

	for cap in _junction_caps:
		if is_instance_valid(cap):
			if cap.get_parent(): cap.get_parent().remove_child(cap)
			cap.queue_free()
	_junction_caps.clear()

	var all_curves: Array[Curve3D] = []
	var roads_to_build: Array[Dictionary] = completed_roads.duplicate()
	if current_waypoints.size() >= 2:
		roads_to_build.append({
			"waypoints": current_waypoints,
			"closed": current_closed,
			"preset": current_preset,
			"use_v3": current_use_v3,
			"shoulder_width": current_shoulder_width,
			"ramp_mode": current_ramp_mode,
			"race_gates": current_race_gates,
		})

	var cfg_sig := str(v3_cfg)
	var active_sigs: Dictionary = {}
	var precomputed: Array[Dictionary] = []
	var node_hit_counts: Dictionary = {}
	for r_idx in range(roads_to_build.size()):
		var r_info: Dictionary = roads_to_build[r_idx]
		var r_preset: int = clampi(int(r_info.get("preset", RoadPreset.ASPHALT)), 0, ROAD_PRESETS.size() - 1)
		var r_use_v3: bool = bool(r_info.get("use_v3", use_v3_road))
		var r_shoulder: float = float(r_info.get("shoulder_width", -1.0))
		var r_ramp: int = int(r_info.get("ramp_mode", RoadRampGeneratorScript.RampMode.DIRECT))
		var r_gates: bool = bool(r_info.get("race_gates", false))
		var r_cfg: Dictionary = get_preset_cfg(r_preset, r_shoulder)
		var wps: Array[Vector3] = []
		for p in r_info["waypoints"]:
			wps.append(p)
			var key := Vector2i(roundi(p.x * 0.5), roundi(p.z * 0.5))
			node_hit_counts[key] = {"count": node_hit_counts.get(key, {}).get("count", 0) + 1, "pos": p}
		var sig := "%s|%s|%d|%s|%.2f|%d|%s|%s" % [str(wps), str(r_info["closed"]), r_preset, str(r_use_v3), float(r_cfg.get("shoulder_width", 1.0)), r_ramp, str(r_gates), cfg_sig if r_use_v3 else ""]
		active_sigs[sig] = true
		# Subida automatica: si un tramo pide mas pendiente de la permitida, la carretera se alarga
		# (quiebre o espiral). Los nodos guardados NO cambian; solo el trazado que se construye.
		var build_wps: Array[Vector3] = wps
		if r_use_v3 and bool(v3_cfg.get("auto_climb", true)):
			build_wps = RoadRampGeneratorScript.expand_waypoints_for_grade(
				wps, bool(r_info["closed"]), float(v3_cfg.get("grade_limit", 0.14)),
				maxf(float(r_cfg.get("plan_min_radius", 25.0)) * 1.8, 40.0))
		precomputed.append({ "wps": build_wps, "closed": r_info["closed"], "use_v3": r_use_v3, "ramp_mode": r_ramp, "race_gates": r_gates, "cfg": r_cfg, "sig": sig })

	for old_sig in _segment_cache.keys():
		if not active_sigs.has(old_sig):
			var old_entry: Dictionary = _segment_cache[old_sig]
			var old_n: Node3D = old_entry.get("node")
			if is_instance_valid(old_n):
				if old_n.get_parent(): old_n.get_parent().remove_child(old_n)
				old_n.queue_free()
			_segment_cache.erase(old_sig)

	for r_idx in range(precomputed.size()):
		var item: Dictionary = precomputed[r_idx]
		var wps: Array[Vector3] = item["wps"]
		var r_closed: bool = item["closed"]
		var r_use_v3: bool = item["use_v3"]
		var r_cfg: Dictionary = item["cfg"]
		var sig: String = item["sig"]
		if _segment_cache.has(sig):
			var cached: Dictionary = _segment_cache[sig]
			var c_node: Node3D = cached.get("node")
			var c_curve: Curve3D = cached.get("curve")
			if is_instance_valid(c_node) and c_curve != null:
				c_node.name = "RoadSegment_%d" % r_idx
				if c_node.get_parent() != _roads_container:
					_roads_container.add_child(c_node)
				all_curves.append(c_curve)
				if r_idx == precomputed.size() - 1:
					last_road_result = cached.get("res")
				continue

		var built_node: Node3D = null
		var built_curve: Curve3D = null
		var built_res = null
		if r_use_v3:
			var v3_res: Dictionary = RoadV3BuilderScript.build_v3_road_node(wps, r_closed, r_cfg)
			var res := InertialRoadGeneratorScript.RoadResult.new()
			res.curve = v3_res["curve"]
			res.total_length = float(v3_res["total_length"])
			res.min_detected_radius = float(v3_res["min_radius"])
			res.success = (res.total_length > 0.5)
			built_res = res
			if res.success and res.curve:
				built_curve = res.curve
				built_node = v3_res["node"]
		else:
			var res = InertialRoadGeneratorScript.generate_road(wps, r_closed, Vector3.ZERO, float(r_cfg["plan_min_radius"]))
			built_res = res
			if res.success and res.curve:
				built_curve = res.curve
				var m_cfg := r_cfg.duplicate()
				m_cfg["closed_loop"] = r_closed
				built_node = RoadMeshBuilderScript.build_road_node(res.curve, m_cfg)

		if r_idx == precomputed.size() - 1:
			last_road_result = built_res
		if built_node != null and built_curve != null:
			var other_curves: Array[Curve3D] = []
			for c_sig in _segment_cache.keys():
				if c_sig != sig:
					var cc: Curve3D = _segment_cache[c_sig].get("curve")
					if cc != null:
						other_curves.append(cc)
			# Una sola pasada: muestrea el terreno, clasifica (terraplen / puente / trinchera /
			# tunel) y reparte cada tramo a su constructor.
			RoadStructuresScript.attach_all(
				built_node, built_curve, float(r_cfg.get("road_half_width", 3.5)),
				ground_height_fn, tunnel_carve_fn, other_curves,
				int(item.get("ramp_mode", 0)) == RoadRampGeneratorScript.RampMode.EMBANKMENT)
			if bool(item.get("race_gates", false)):
				_attach_road_race_gates(built_node, built_curve, float(r_cfg.get("road_width", 7.0)), r_closed, r_idx)
			built_node.name = "RoadSegment_%d" % r_idx
			_roads_container.add_child(built_node)
			all_curves.append(built_curve)
			_segment_cache[sig] = { "node": built_node, "curve": built_curve, "res": built_res }

	# Generar empalmes procedurales T/X en nodos compartidos por >= 2 tramos
	for j_info: Dictionary in node_hit_counts.values():
		if j_info["count"] >= 2:
			_spawn_junction_cap(_roads_container, j_info["pos"])

	return all_curves

func _attach_road_race_gates(road_node: Node3D, curve: Curve3D, road_width: float, closed: bool, road_idx: int = 0) -> void:
	var total_len := curve.get_baked_length()
	if total_len < 2.0:
		return
	var gate_w := road_width + 1.2
	var track_id := "road_%d" % road_idx
	if closed:
		_place_gate_on_curve(road_node, curve, total_len, 0.0, "start_finish", gate_w, track_id)
	else:
		_place_gate_on_curve(road_node, curve, total_len, minf(2.0, total_len * 0.15), "start", gate_w, track_id)
		_place_gate_on_curve(road_node, curve, total_len, maxf(total_len - 2.0, total_len * 0.85), "finish", gate_w, track_id)

func _place_gate_on_curve(road_node: Node3D, curve: Curve3D, total_len: float, offset: float, gate_type: String, gate_w: float, track_id: String = "") -> void:
	var pos := curve.sample_baked(offset)
	var fwd := curve.sample_baked(minf(offset + 0.5, total_len)) - curve.sample_baked(maxf(offset - 0.5, 0.0))
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	else:
		fwd = fwd.normalized()
	var gate: Node3D = RaceGateBuilderScript.build_gate(gate_type, gate_w, 4.6, 0.16, track_id, true)
	gate.position = pos
	gate.basis = Basis.looking_at(fwd, Vector3.UP)
	road_node.add_child(gate)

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
	_junction_caps.append(cap)

func serialize_roads() -> Array:
	var out: Array = []
	var all_r := completed_roads.duplicate()
	if current_waypoints.size() >= 2:
		all_r.append({
			"waypoints": current_waypoints,
			"closed": current_closed,
			"preset": current_preset,
			"use_v3": current_use_v3,
			"shoulder_width": current_shoulder_width,
			"ramp_mode": current_ramp_mode,
			"race_gates": current_race_gates,
		})
	for r in all_r:
		var wp_arr: Array = []
		for p: Vector3 in r["waypoints"]:
			wp_arr.append({"x": p.x, "y": p.y, "z": p.z})
		out.append({
			"waypoints": wp_arr,
			"closed": r["closed"],
			"preset": int(r.get("preset", RoadPreset.ASPHALT)),
			"use_v3": bool(r.get("use_v3", use_v3_road)),
			"shoulder_width": float(r.get("shoulder_width", 1.0)),
			"ramp_mode": int(r.get("ramp_mode", RoadRampGeneratorScript.RampMode.DIRECT)),
			"race_gates": bool(r.get("race_gates", false)),
		})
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
				var p_idx := clampi(int(r.get("preset", RoadPreset.ASPHALT)), 0, ROAD_PRESETS.size() - 1)
				var def_sh: float = float(ROAD_PRESETS[p_idx]["shoulder_width"])
				completed_roads.append({
					"waypoints": wps,
					"closed": bool(r.get("closed", false)),
					"preset": p_idx,
					"use_v3": bool(r.get("use_v3", use_v3_road)),
					"shoulder_width": float(r.get("shoulder_width", def_sh)),
					"ramp_mode": int(r.get("ramp_mode", RoadRampGeneratorScript.RampMode.DIRECT)),
					"race_gates": bool(r.get("race_gates", false)),
				})
