#==============================================================================
# Archivo: res://map_editor/structure_builder_tool.gd
# Descripción: Herramienta de construcción de estructuras físicas modulares
#              (bloques, rampas, pilares, puentes, muros, plataformas) con
#              pivote en base Y=0, vista previa fantasma, rotación, snap y undo.
#==============================================================================
class_name StructureBuilderTool
extends Node3D

const PRESETS: Array[Dictionary] = [
	{ "id": "block",    "name": "🧱 Bloque",     "size": Vector3(4.0, 2.0, 4.0), "color": Color(0.45, 0.50, 0.58) },
	{ "id": "ramp",     "name": "📐 Rampa",      "size": Vector3(4.0, 2.0, 6.0), "color": Color(0.85, 0.55, 0.20) },
	{ "id": "pillar",   "name": "🏛️ Pilar",      "size": Vector3(1.5, 6.0, 1.5), "color": Color(0.55, 0.58, 0.62) },
	{ "id": "bridge",   "name": "🌉 Puente",     "size": Vector3(4.0, 0.6, 8.0), "color": Color(0.35, 0.45, 0.60) },
	{ "id": "wall",          "name": "🚧 Muro",       "size": Vector3(4.0, 1.5, 0.6),  "color": Color(0.75, 0.35, 0.25) },
	{ "id": "platform",      "name": "⚡ Plataforma", "size": Vector3(6.0, 0.5, 6.0),  "color": Color(0.32, 0.52, 0.48) },
	{ "id": "vehicle_spawn", "name": "🚩 Spawn",      "size": Vector3(3.6, 0.25, 5.0), "color": Color(0.15, 0.85, 0.45), "unique": true },
]

var _container: Node3D = null
var _placed_records: Array[Dictionary] = [] # { "node": StaticBody3D, "preset": int, "pos": Vector3, "yaw": float }
var _ghost_mi: MeshInstance3D = null
var _ghost_mat: StandardMaterial3D = null
var _last_ghost_preset: int = -1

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

func _spawn_body(world_root: Node3D, idx: int, pos: Vector3, yaw_deg: float) -> StaticBody3D:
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
	body.add_child(cs)

	_container.add_child(body)
	_placed_records.append({ "node": body, "preset": idx, "pos": pos, "yaw": yaw_deg })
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
			out.append({ "preset": rec["preset"], "x": p.x, "y": p.y, "z": p.z, "yaw": rec["yaw"] })
	return out

func deserialize(world_root: Node3D, arr: Array) -> void:
	clear_all()
	for item in arr:
		if item is Dictionary:
			var idx := int(item.get("preset", 0))
			var pos := Vector3(float(item.get("x", 0.0)), float(item.get("y", 0.0)), float(item.get("z", 0.0)))
			var yaw := float(item.get("yaw", 0.0))
			_spawn_body(world_root, idx, pos, yaw)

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
