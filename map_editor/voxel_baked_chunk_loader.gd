#==============================================================================
# Archivo: res://map_editor/voxel_baked_chunk_loader.gd
# Descripción: Cargador y caché por chunks (32x32m) que hornea bloques de
#              VoxelTerrain a MeshInstance3D + StaticBody3D bajo demanda y
#              reutiliza chunks ya cocinados salvo los marcados como sucios.
#==============================================================================
class_name VoxelBakedChunkLoader
extends Node3D

const CHUNK_XZ: int = 32
const MIN_Y: int = -24
const MAX_Y: int = 64
const SIZE_Y: int = MAX_Y - MIN_Y

var _baked_chunks: Dictionary = {} # Vector2i -> StaticBody3D
var _dirty_chunks: Dictionary = {} # Vector2i -> bool
var _buf = null                    # VoxelBuffer reutilizable
var _cached_pad_key: Vector2i = Vector2i(-1, -1)
var _streaming_active: bool = false

func set_streaming_active(active: bool) -> void:
	_streaming_active = active
	visible = active
	for body: StaticBody3D in _baked_chunks.values():
		if is_instance_valid(body):
			var cs := body.get_node_or_null("BakedCol") as CollisionShape3D
			if cs:
				cs.disabled = not active

func mark_dirty_region(world_pos: Vector3, radius: float) -> void:
	var min_cx := floori((world_pos.x - radius - 2.0) / float(CHUNK_XZ))
	var max_cx := floori((world_pos.x + radius + 2.0) / float(CHUNK_XZ))
	var min_cz := floori((world_pos.z - radius - 2.0) / float(CHUNK_XZ))
	var max_cz := floori((world_pos.z + radius + 2.0) / float(CHUNK_XZ))
	for cz in range(min_cz, max_cz + 1):
		for cx in range(min_cx, max_cx + 1):
			_dirty_chunks[Vector2i(cx, cz)] = true

func mark_all_dirty() -> void:
	for coords: Vector2i in _baked_chunks.keys():
		_dirty_chunks[coords] = true

func clear_cache() -> void:
	for body: StaticBody3D in _baked_chunks.values():
		if is_instance_valid(body):
			if body.get_parent():
				body.get_parent().remove_child(body)
			body.free()
	_baked_chunks.clear()
	_dirty_chunks.clear()
	_buf = null
	_cached_pad_key = Vector2i(-1, -1)

func get_cached_chunk_count() -> int:
	return _baked_chunks.size()

func bake_initial_area(center: Vector3, voxel_tool, mesher, material: Material, radius_chunks: int = 2) -> void:
	set_streaming_active(true)
	var ccx := floori(center.x / float(CHUNK_XZ))
	var ccz := floori(center.z / float(CHUNK_XZ))
	for dz in range(-radius_chunks, radius_chunks + 1):
		for dx in range(-radius_chunks, radius_chunks + 1):
			_ensure_chunk_baked(Vector2i(ccx + dx, ccz + dz), voxel_tool, mesher, material)

func update_streaming(
	focus_pos: Vector3,
	voxel_tool,
	mesher,
	material: Material,
	radius_chunks: int = 5,
	max_bakes_per_frame: int = 2
) -> void:
	if not _streaming_active or voxel_tool == null or mesher == null:
		return
	var ccx := floori(focus_pos.x / float(CHUNK_XZ))
	var ccz := floori(focus_pos.z / float(CHUNK_XZ))

	# Ocultar chunks fuera de rango (manteniéndolos en caché para no recocinarlos)
	for coords: Vector2i in _baked_chunks.keys():
		var body: StaticBody3D = _baked_chunks[coords]
		if not is_instance_valid(body):
			continue
		var in_range: bool = abs(coords.x - ccx) <= radius_chunks and abs(coords.y - ccz) <= radius_chunks
		body.visible = in_range
		var cs := body.get_node_or_null("BakedCol") as CollisionShape3D
		if cs:
			cs.disabled = not in_range

	var bakes_done := 0
	for r in range(0, radius_chunks + 1):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dz) != r:
					continue
				var coords := Vector2i(ccx + dx, ccz + dz)
				if not _baked_chunks.has(coords) or _dirty_chunks.has(coords):
					if _ensure_chunk_baked(coords, voxel_tool, mesher, material):
						bakes_done += 1
						if bakes_done >= max_bakes_per_frame:
							return

func _ensure_chunk_baked(coords: Vector2i, voxel_tool, mesher, material: Material) -> bool:
	if _baked_chunks.has(coords) and not _dirty_chunks.has(coords):
		var existing: StaticBody3D = _baked_chunks[coords]
		if is_instance_valid(existing):
			existing.visible = true
			var cs := existing.get_node_or_null("BakedCol") as CollisionShape3D
			if cs: cs.disabled = false
		return false

	if voxel_tool == null or mesher == null or not ClassDB.class_exists("VoxelBuffer"):
		return false

	var origin_i := Vector3i(coords.x * CHUNK_XZ, MIN_Y, coords.y * CHUNK_XZ)
	var box := AABB(Vector3(origin_i), Vector3(CHUNK_XZ, SIZE_Y, CHUNK_XZ))
	if not voxel_tool.call("is_area_editable", box):
		return false

	var min_pad: int = int(mesher.call("get_minimum_padding"))
	var max_pad: int = int(mesher.call("get_maximum_padding"))
	var pad_key := Vector2i(min_pad, max_pad)
	if _buf == null or _cached_pad_key != pad_key:
		_buf = ClassDB.instantiate("VoxelBuffer")
		_buf.call("create", CHUNK_XZ + min_pad + max_pad, SIZE_Y + min_pad + max_pad, CHUNK_XZ + min_pad + max_pad)
		_cached_pad_key = pad_key

	voxel_tool.call("copy", origin_i - Vector3i(min_pad, min_pad, min_pad), _buf, 1 << 1)
	var mats: Array[Material] = []
	if material:
		mats.append(material)
	var mesh: Mesh = mesher.call("build_mesh", _buf, mats, {})

	# Si había un chunk previo sucio, reemplazarlo
	if _baked_chunks.has(coords):
		var old_b: StaticBody3D = _baked_chunks[coords]
		_baked_chunks.erase(coords)
		if is_instance_valid(old_b):
			if old_b.get_parent(): old_b.get_parent().remove_child(old_b)
			old_b.free()
	_dirty_chunks.erase(coords)

	if mesh == null or mesh.get_surface_count() == 0:
		return false

	var body := StaticBody3D.new()
	body.name = "BakedChunk_%d_%d" % [coords.x, coords.y]
	# build_mesh ya emite vértices relativos a origin_i (sin restar min_pad)
	body.position = Vector3(origin_i)
	body.add_to_group("terrain")

	var mi := MeshInstance3D.new()
	mi.name = "BakedMesh"
	mi.mesh = mesh
	if material:
		mi.material_override = material
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	cs.name = "BakedCol"
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)

	add_child(body)
	_baked_chunks[coords] = body
	return true
