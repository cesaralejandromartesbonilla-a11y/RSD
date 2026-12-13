#==============================================================================
# Archivo: res://map_editor/road_node_editor.gd
# Descripción: Editor alternativo simplificado para Road Tool (Modo Editar):
#              selección individual/grupo/recuadro, rejilla fija (2m),
#              copiar/pegar (Ctrl+C / Ctrl+V) y elevación E/Q.
#==============================================================================
class_name RoadNodeEditor
extends RefCounted

const GRID_STEP_XZ: float = 2.0
const GRID_STEP_Y: float = 0.5

var edit_mode_active: bool = false
var grid_snap_enabled: bool = false

var selected_nodes: Array[Dictionary] = [] # [{ "road_idx": int, "node_idx": int }]
var _clipboard_wps: Array[Vector3] = []
var _clipboard_meta: Dictionary = {}

var is_box_selecting: bool = false
var box_start_screen: Vector2 = Vector2.ZERO
var box_end_screen: Vector2 = Vector2.ZERO

func clear_selection() -> void:
	selected_nodes.clear()

func is_selected(road_idx: int, node_idx: int) -> bool:
	for s in selected_nodes:
		if int(s["road_idx"]) == road_idx and int(s["node_idx"]) == node_idx:
			return true
	return false

func select_single(road_idx: int, node_idx: int) -> void:
	selected_nodes.clear()
	selected_nodes.append({ "road_idx": road_idx, "node_idx": node_idx })

func toggle_selection(road_idx: int, node_idx: int) -> void:
	for i in range(selected_nodes.size()):
		if int(selected_nodes[i]["road_idx"]) == road_idx and int(selected_nodes[i]["node_idx"]) == node_idx:
			selected_nodes.remove_at(i)
			return
	selected_nodes.append({ "road_idx": road_idx, "node_idx": node_idx })

func select_all_nodes(road_network) -> void:
	selected_nodes.clear()
	if road_network == null:
		return
	for nd in road_network.get_all_node_positions():
		selected_nodes.append({ "road_idx": int(nd["road_idx"]), "node_idx": int(nd["node_idx"]) })

func select_in_screen_rect(cam: Camera3D, road_network, rect: Rect2, additive: bool) -> int:
	if not additive:
		selected_nodes.clear()
	if cam == null or road_network == null:
		return 0
	var added := 0
	for nd in road_network.get_all_node_positions():
		var p3: Vector3 = Vector3(nd["pos"]) + Vector3(0.0, 0.85, 0.0)
		if cam.is_position_behind(p3):
			continue
		var p2 := cam.unproject_position(p3)
		if rect.has_point(p2):
			var r_idx := int(nd["road_idx"])
			var n_idx := int(nd["node_idx"])
			if not is_selected(r_idx, n_idx):
				selected_nodes.append({ "road_idx": r_idx, "node_idx": n_idx })
				added += 1
	return added

func snap_pos(pos: Vector3) -> Vector3:
	if not grid_snap_enabled:
		return pos
	return Vector3(
		snappedf(pos.x, GRID_STEP_XZ),
		snappedf(pos.y, GRID_STEP_Y),
		snappedf(pos.z, GRID_STEP_XZ)
	)

func move_selected_by(road_network, delta: Vector3, base_positions: Dictionary) -> void:
	if road_network == null or selected_nodes.is_empty():
		return
	for s in selected_nodes:
		var r_idx := int(s["road_idx"])
		var n_idx := int(s["node_idx"])
		var key := "%d:%d" % [r_idx, n_idx]
		if not base_positions.has(key):
			continue
		var target: Vector3 = snap_pos(Vector3(base_positions[key]) + delta)
		road_network.move_node(r_idx, n_idx, target)

func capture_selected_positions(road_network) -> Dictionary:
	var out: Dictionary = {}
	if road_network == null:
		return out
	for s in selected_nodes:
		var r_idx := int(s["road_idx"])
		var n_idx := int(s["node_idx"])
		out["%d:%d" % [r_idx, n_idx]] = road_network.get_node_pos(r_idx, n_idx)
	return out

func elevate_selected(road_network, delta_y: float) -> bool:
	if road_network == null or selected_nodes.is_empty():
		return false
	var did := false
	for s in selected_nodes:
		if road_network.elevate_node(int(s["road_idx"]), int(s["node_idx"]), delta_y):
			did = true
	return did

func delete_selected(road_network, whole_roads: bool = false) -> bool:
	if road_network == null or selected_nodes.is_empty():
		return false
	var did := false
	if whole_roads:
		var road_ids: Array[int] = []
		for s in selected_nodes:
			var r_idx := int(s["road_idx"])
			if not road_ids.has(r_idx):
				road_ids.append(r_idx)
		road_ids.sort()
		road_ids.reverse()
		for r_idx in road_ids:
			if road_network.delete_road(r_idx):
				did = true
	else:
		var sorted := selected_nodes.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["road_idx"]) != int(b["road_idx"]):
				return int(a["road_idx"]) > int(b["road_idx"])
			return int(a["node_idx"]) > int(b["node_idx"])
		)
		for s in sorted:
			if road_network.delete_node(int(s["road_idx"]), int(s["node_idx"])):
				did = true
	if did:
		selected_nodes.clear()
	return did

func copy_selected(road_network) -> int:
	_clipboard_wps.clear()
	_clipboard_meta.clear()
	if road_network == null or selected_nodes.size() < 2:
		return 0
	var grouped: Dictionary = {}
	for s in selected_nodes:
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
		return 0
	best_indices.sort()
	for ni_v in best_indices:
		_clipboard_wps.append(road_network.get_node_pos(best_r, int(ni_v)))
	var src_r: Dictionary = road_network.completed_roads[best_r] if best_r >= 0 and best_r < road_network.completed_roads.size() else {}
	_clipboard_meta = {
		"closed": bool(src_r.get("closed", road_network.current_closed)) and best_indices.size() == (src_r.get("waypoints", road_network.current_waypoints) as Array).size(),
		"preset": int(src_r.get("preset", road_network.current_preset)),
		"use_v3": bool(src_r.get("use_v3", road_network.current_use_v3)),
		"shoulder_width": float(src_r.get("shoulder_width", road_network.current_shoulder_width)),
		"ramp_mode": int(src_r.get("ramp_mode", road_network.current_ramp_mode)),
	}
	return _clipboard_wps.size()

func has_clipboard() -> bool:
	return _clipboard_wps.size() >= 2

func paste_clipboard(road_network, target_center: Vector3, use_target: bool = false) -> bool:
	if road_network == null or _clipboard_wps.size() < 2:
		return false
	var offset := Vector3(12.0, 0.0, 12.0)
	if use_target:
		var c := Vector3.ZERO
		for p in _clipboard_wps:
			c += p
		c /= float(_clipboard_wps.size())
		offset = Vector3(target_center.x - c.x, 0.0, target_center.z - c.z)
	var wps: Array[Vector3] = []
	for p in _clipboard_wps:
		wps.append(snap_pos(p + offset))
	road_network.completed_roads.append({
		"waypoints": wps,
		"closed": bool(_clipboard_meta.get("closed", false)),
		"preset": int(_clipboard_meta.get("preset", road_network.current_preset)),
		"use_v3": bool(_clipboard_meta.get("use_v3", road_network.current_use_v3)),
		"shoulder_width": float(_clipboard_meta.get("shoulder_width", road_network.current_shoulder_width)),
		"ramp_mode": int(_clipboard_meta.get("ramp_mode", road_network.current_ramp_mode)),
	})
	var new_r_idx: int = road_network.completed_roads.size() - 1
	selected_nodes.clear()
	for ni in range(wps.size()):
		selected_nodes.append({ "road_idx": new_r_idx, "node_idx": ni })
	return true
