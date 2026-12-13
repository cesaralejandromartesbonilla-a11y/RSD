#==============================================================================
# Archivo: res://map_editor/structure_builder_tool.gd
# Descripción: Herramienta de construcción de estructuras físicas modulares
#              (bloques, rampas, pilares, puentes, muros, plataformas) con
#              pivote en base Y=0, vista previa fantasma, rotación, snap y undo.
#==============================================================================
class_name StructureBuilderTool
extends Node3D

const RaceGateBuilderScript = preload("res://map_editor/race_gate_builder.gd")

const PRESETS: Array[Dictionary] = [
	{ "id": "block",         "name": "🧱 Bloque",     "size": Vector3(4.0, 2.0, 4.0),  "color": Color(0.45, 0.50, 0.58) },
	{ "id": "ramp",          "name": "📐 Rampa",      "size": Vector3(4.0, 2.0, 6.0),  "color": Color(0.85, 0.55, 0.20) },
	{ "id": "pillar",        "name": "🏛️ Pilar",      "size": Vector3(1.5, 6.0, 1.5),  "color": Color(0.55, 0.58, 0.62) },
	{ "id": "bridge",        "name": "🌉 Puente",     "size": Vector3(4.0, 0.6, 8.0),  "color": Color(0.35, 0.45, 0.60) },
	{ "id": "wall",          "name": "🚧 Muro",       "size": Vector3(4.0, 1.5, 0.6),  "color": Color(0.75, 0.35, 0.25) },
	{ "id": "platform",      "name": "⚡ Plataforma", "size": Vector3(6.0, 0.5, 6.0),  "color": Color(0.32, 0.52, 0.48) },
	{ "id": "vehicle_spawn", "name": "🚩 Spawn",      "size": Vector3(3.6, 0.25, 5.0), "color": Color(0.15, 0.85, 0.45), "unique": true },
	{ "id": "start_line",    "name": "🚦 Partida",    "size": Vector3(8.5, 4.6, 1.2),  "color": Color(0.15, 0.88, 0.45), "gate": "start" },
	{ "id": "finish_line",   "name": "🏁 Meta",       "size": Vector3(8.5, 4.6, 1.2),  "color": Color(0.95, 0.95, 0.95), "gate": "finish" },
]

var _container: Node3D = null
var _placed_records: Array[Dictionary] = [] # { "node": StaticBody3D, "preset": int, "pos": Vector3, "yaw": float, "track_id": String }
var _ghost_mi: MeshInstance3D = null
var _ghost_mat: StandardMaterial3D = null
var _last_ghost_preset: int = -1
var _pending_link_start_idx: int = -1
var _link_counter: int = 0
var _links_mi: MeshInstance3D = null

func _ready() -> void:
	_build_ghost()

func _build_ghost() -> void:
	_ghost_mi = MeshInstance3D.new()
	_ghost_mi.name = "StructureGhostPreview"
	_ghost_mi.visible = false
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.albedo_color = Color(0.20, 0.85, 0.65, 0.45)
	_ghost_mat.emission_enabled = true
	_ghost_mat.emission = Color(0.20, 0.85, 0.65)
	_ghost_mat.emission_energy_multiplier = 0.6
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost_mi.material_override = _ghost_mat
	_ghost_mi.mesh = _build_mesh_for_preset(0)
	_last_ghost_preset = 0
	add_child(_ghost_mi)

func hide_preview() -> void:
	if _ghost_mi:
		_ghost_mi.visible = false

func get_snapped_pos(hit_pos: Vector3, snap_grid: bool) -> Vector3:
	if not snap_grid:
		return hit_pos
	return Vector3(roundf(hit_pos.x), snappedf(hit_pos.y, 0.5), roundf(hit_pos.z))

func update_preview(hit_pos: Vector3, preset_idx: int, yaw_deg: float, snap_grid: bool, demolish: bool) -> void:
	if _ghost_mi == null:
		return
	var idx := clampi(preset_idx, 0, PRESETS.size() - 1)
	if idx != _last_ghost_preset:
		_ghost_mi.mesh = _build_mesh_for_preset(idx)
		_last_ghost_preset = idx
	_ghost_mi.visible = true
	_ghost_mi.position = get_snapped_pos(hit_pos, snap_grid) + Vector3(0.0, 0.02, 0.0)
	_ghost_mi.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	if demolish:
		_ghost_mat.albedo_color = Color(0.95, 0.25, 0.20, 0.45)
		_ghost_mat.emission = Color(0.95, 0.25, 0.20)
	else:
		_ghost_mat.albedo_color = Color(0.20, 0.85, 0.65, 0.45)
		_ghost_mat.emission = Color(0.20, 0.85, 0.65)

func place_structure(world_root: Node3D, hit_pos: Vector3, preset_idx: int, yaw_deg: float, snap_grid: bool = true) -> StaticBody3D:
	var idx := clampi(preset_idx, 0, PRESETS.size() - 1)
	var pos := get_snapped_pos(hit_pos, snap_grid)
	return _spawn_body(world_root, idx, pos, yaw_deg)

func _spawn_body(world_root: Node3D, idx: int, pos: Vector3, yaw_deg: float, track_id: String = "") -> StaticBody3D:
	if world_root == null:
		return null
	if _container == null or not is_instance_valid(_container) or _container.get_parent() != world_root:
		_container = world_root.get_node_or_null("PlacedStructures") as Node3D
		if _container == null:
			_container = Node3D.new()
			_container.name = "PlacedStructures"
			world_root.add_child(_container)

	var p: Dictionary = PRESETS[idx]
	if p.get("unique", false):
		for i in range(_placed_records.size() - 1, -1, -1):
			if int(_placed_records[i].get("preset", -1)) == idx:
				var old_n = _placed_records[i].get("node")
				_placed_records.remove_at(i)
				if old_n != null and is_instance_valid(old_n):
					if old_n.get_parent(): old_n.get_parent().remove_child(old_n)
					old_n.queue_free()
	var body := StaticBody3D.new()
	body.name = "Struct_%s_%d" % [p["id"], _placed_records.size()]
	body.position = pos
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	body.add_to_group("road")
	body.add_to_group("structure")
	body.set_meta("surface_type", "asphalt")
	body.set_meta("is_placed_structure", true)

	var mi := MeshInstance3D.new()
	mi.mesh = _build_mesh_for_preset(idx)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = p["color"]
	mat.roughness = 0.82
	mi.material_override = mat
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	cs.shape = _build_shape_for_preset(idx)
	if p["id"] != "ramp":
		cs.position = Vector3(0.0, (p["size"] as Vector3).y * 0.5, 0.0)
	if p.has("gate"):
		# Estructura de línea de Partida / Meta (Area3D interactiva sin bloquear el paso)
		mi.queue_free()
		cs.queue_free()
		var gate_node := RaceGateBuilderScript.build_gate(str(p["gate"]), 8.5, 4.6, 0.0, track_id, false)
		body.add_child(gate_node)
		body.set_meta("gate_type", str(p["gate"]))
		body.set_meta("track_id", track_id)
		# Collider mínimo en la base lateral solo para poder seleccionarla/demolerla
		var base_cs := CollisionShape3D.new()
		var base_bs := BoxShape3D.new()
		base_bs.size = Vector3(0.6, 4.6, 0.6)
		base_cs.shape = base_bs
		base_cs.position = Vector3(-4.25, 2.3, 0.0)
		body.add_child(base_cs)
	else:
		body.add_child(cs)

	_container.add_child(body)
	_placed_records.append({ "node": body, "preset": idx, "pos": pos, "yaw": yaw_deg, "track_id": track_id })
	if track_id != "":
		_refresh_link_lines()
	return body

func undo_last() -> bool:
	while not _placed_records.is_empty():
		var rec: Dictionary = _placed_records.pop_back()
		var n = rec.get("node")
		if n != null and is_instance_valid(n):
			if n.get_parent():
				n.get_parent().remove_child(n)
			n.queue_free()
			return true
	return false

func remove_structure_node(obj: Object) -> bool:
	if not (obj is Node):
		return false
	var node := obj as Node
	if not node.has_meta("is_placed_structure"):
		return false
	for i in range(_placed_records.size() - 1, -1, -1):
		if _placed_records[i].get("node") == node:
			_placed_records.remove_at(i)
			break
	if node.get_parent():
		node.get_parent().remove_child(node)
	node.queue_free()
	return true

func clear_all() -> void:
	for rec in _placed_records:
		var n = rec.get("node")
		if n != null and is_instance_valid(n):
			if n.get_parent():
				n.get_parent().remove_child(n)
			n.queue_free()
	_placed_records.clear()
	_pending_link_start_idx = -1
	_refresh_link_lines()

func link_gate_node(obj: Object) -> String:
	if not (obj is Node):
		return ""
	var idx := _find_record_index(obj as Node)
	if idx < 0:
		return ""
	var rec: Dictionary = _placed_records[idx]
	var preset_idx := int(rec.get("preset", -1))
	if preset_idx < 0 or preset_idx >= PRESETS.size() or not PRESETS[preset_idx].has("gate"):
		return ""
	var gtype := str(PRESETS[preset_idx]["gate"])
	if gtype == "start":
		_pending_link_start_idx = idx
		return "🚦 Partida seleccionada — apunta a una Meta y pulsa [L]"
	elif gtype == "finish":
		if _pending_link_start_idx < 0 or _pending_link_start_idx >= _placed_records.size():
			return "⚠️ Primero selecciona una Partida con [L]"
		_link_counter += 1
		var tid := "link_%d" % _link_counter
		_apply_track_id_to_record(_pending_link_start_idx, tid)
		_apply_track_id_to_record(idx, tid)
		_pending_link_start_idx = -1
		_refresh_link_lines()
		return "🔗 Partida y Meta vinculadas (%s)" % tid
	return ""

func _find_record_index(node: Node) -> int:
	var cur: Node = node
	while cur != null:
		if cur.has_meta("is_placed_structure"):
			for i in range(_placed_records.size()):
				if _placed_records[i].get("node") == cur:
					return i
			return -1
		cur = cur.get_parent()
	return -1

func _apply_track_id_to_record(idx: int, track_id: String) -> void:
	_placed_records[idx]["track_id"] = track_id
	var body: Node = _placed_records[idx].get("node")
	if body == null or not is_instance_valid(body):
		return
	body.set_meta("track_id", track_id)
	for ch in body.get_children():
		if ch.name.begins_with("RaceGate_"):
			ch.set_meta("track_id", track_id)
			for sub in ch.get_children():
				if sub is Area3D:
					sub.set_meta("track_id", track_id)

func _refresh_link_lines() -> void:
	if _links_mi == null or not is_instance_valid(_links_mi):
		_links_mi = MeshInstance3D.new()
		_links_mi.name = "RaceGateLinkLines"
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.25, 0.92, 1.0, 0.9)
		_links_mi.material_override = mat
		add_child(_links_mi)
	var by_id: Dictionary = {}
	for rec in _placed_records:
		var tid := str(rec.get("track_id", ""))
		if tid == "":
			continue
		if not by_id.has(tid):
			by_id[tid] = []
		by_id[tid].append(Vector3(rec["pos"]) + Vector3(0.0, 4.2, 0.0))
	var im := ImmediateMesh.new()
	var has_line := false
	for pts in by_id.values():
		if (pts as Array).size() >= 2:
			if not has_line:
				im.surface_begin(Mesh.PRIMITIVE_LINES)
				has_line = true
			im.surface_add_vertex(pts[0])
			im.surface_add_vertex(pts[1])
	if has_line:
		im.surface_end()
	_links_mi.mesh = im

func get_linked_pairs_count() -> int:
	var by_id: Dictionary = {}
	for rec in _placed_records:
		var tid := str(rec.get("track_id", ""))
		if tid != "":
			by_id[tid] = int(by_id.get(tid, 0)) + 1
	var pairs := 0
	for cnt in by_id.values():
		if int(cnt) >= 2:
			pairs += 1
	return pairs

func get_structure_count() -> int:
	return _placed_records.size()

func get_vehicle_spawn_transform() -> Dictionary:
	for rec in _placed_records:
		var idx := int(rec.get("preset", -1))
		if idx >= 0 and idx < PRESETS.size() and PRESETS[idx]["id"] == "vehicle_spawn":
			var n = rec.get("node")
			if n != null and is_instance_valid(n):
				return { "has_spawn": true, "position": rec["pos"], "yaw_deg": rec["yaw"] }
	return { "has_spawn": false, "position": Vector3.ZERO, "yaw_deg": 0.0 }

func serialize() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rec in _placed_records:
		var n = rec.get("node")
		if n != null and is_instance_valid(n):
			var p: Vector3 = rec["pos"]
			out.append({ "preset": rec["preset"], "x": p.x, "y": p.y, "z": p.z, "yaw": rec["yaw"], "track_id": str(rec.get("track_id", "")) })
	return out

func deserialize(world_root: Node3D, arr: Array) -> void:
	clear_all()
	for item in arr:
		if item is Dictionary:
			var idx := int(item.get("preset", 0))
			var pos := Vector3(float(item.get("x", 0.0)), float(item.get("y", 0.0)), float(item.get("z", 0.0)))
			var yaw := float(item.get("yaw", 0.0))
			var tid := str(item.get("track_id", ""))
			_spawn_body(world_root, idx, pos, yaw, tid)
	_refresh_link_lines()

func _build_mesh_for_preset(idx: int) -> Mesh:
	var p: Dictionary = PRESETS[idx]
	var s: Vector3 = p["size"]
	if p["id"] == "ramp":
		return _build_ramp_mesh(s)
	var bm := BoxMesh.new()
	bm.size = s
	# Desplazar vértices +Y/2 para que el pivote quede en la base Y=0
	var st := SurfaceTool.new()
	st.create_from(bm, 0)
	var arr_mesh := st.commit()
	var mdt := MeshDataTool.new()
	mdt.create_from_surface(arr_mesh, 0)
	for i in range(mdt.get_vertex_count()):
		mdt.set_vertex(i, mdt.get_vertex(i) + Vector3(0.0, s.y * 0.5, 0.0))
	arr_mesh.clear_surfaces()
	mdt.commit_to_surface(arr_mesh)
	return arr_mesh

func _build_shape_for_preset(idx: int) -> Shape3D:
	var p: Dictionary = PRESETS[idx]
	var s: Vector3 = p["size"]
	if p["id"] == "ramp":
		var hw := s.x * 0.5
		var hd := s.z * 0.5
		var h := s.y
		var pts := PackedVector3Array([
			Vector3(-hw, 0.0, -hd), Vector3(hw, 0.0, -hd),
			Vector3(-hw, 0.0,  hd), Vector3(hw, 0.0,  hd),
			Vector3(-hw, h,   -hd), Vector3(hw, h,   -hd),
		])
		var cs := ConvexPolygonShape3D.new()
		cs.points = pts
		return cs
	var bs := BoxShape3D.new()
	bs.size = s
	return bs

func _build_ramp_mesh(s: Vector3) -> ArrayMesh:
	var hw := s.x * 0.5
	var hd := s.z * 0.5
	var h := s.y
	var bfl := Vector3(-hw, 0,  hd)
	var bfr := Vector3( hw, 0,  hd)
	var bbl := Vector3(-hw, 0, -hd)
	var bbr := Vector3( hw, 0, -hd)
	var tbl := Vector3(-hw, h, -hd)
	var tbr := Vector3( hw, h, -hd)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add_tri := func(a: Vector3, b: Vector3, c: Vector3):
		var n := (b - a).cross(c - a).normalized()
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(b)
		st.set_normal(n); st.add_vertex(c)
	# Rampa inclinada (frente bajo +Z -> atrás alto -Z)
	add_tri.call(bfl, tbl, tbr)
	add_tri.call(bfl, tbr, bfr)
	# Cara trasera vertical (-Z)
	add_tri.call(bbl, bbr, tbr)
	add_tri.call(bbl, tbr, tbl)
	# Base inferior
	add_tri.call(bfl, bfr, bbr)
	add_tri.call(bfl, bbr, bbl)
	# Lado izquierdo (-X)
	add_tri.call(bfl, bbl, tbl)
	# Lado derecho (+X)
	add_tri.call(bfr, tbr, bbr)
	return st.commit()
