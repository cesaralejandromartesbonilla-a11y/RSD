#==============================================================================
# Archivo: res://map_editor/voxel_baked_chunk_loader.gd
# Descripción: Cargador y caché por chunks (32x32m) que hornea bloques de
#              VoxelTerrain a MeshInstance3D + StaticBody3D bajo demanda,
#              con LOD de malla reducido (2x) para chunks lejanos y limpieza
#              automática de colisionadores y chunks fuera de rango.
#==============================================================================
class_name VoxelBakedChunkLoader
extends Node3D

const CHUNK_XZ: int = 32
const MIN_Y: int = -24
const MAX_Y: int = 64
const SIZE_Y: int = MAX_Y - MIN_Y

var _baked_chunks: Dictionary = {} # Vector2i -> StaticBody3D
var _dirty_chunks: Dictionary = {} # Vector2i -> bool
var _buf = null                    # VoxelBuffer reutilizable (full 1m)
var _lod_src_buf = null            # VoxelBuffer fuente (2x padding)
var _lod_dst_buf = null            # VoxelBuffer destino downscaled (2m)
var _lod_src_size := Vector3i.ZERO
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
		_free_chunk_body(body)
	_baked_chunks.clear()
	_dirty_chunks.clear()
	_buf = null
	_lod_src_buf = null
	_lod_dst_buf = null
	_lod_src_size = Vector3i.ZERO
	_cached_pad_key = Vector2i(-1, -1)

func get_cached_chunk_count() -> int:
	return _baked_chunks.size()

func get_stats() -> Dictionary:
	var active_cols: int = 0
	var total_cols: int = 0
	var full_vis: int = 0
	var lod_vis: int = 0
	for body: StaticBody3D in _baked_chunks.values():
		if not is_instance_valid(body):
			continue
		var cs := body.get_node_or_null("BakedCol") as CollisionShape3D
		if cs:
			total_cols += 1
			if body.visible and not cs.disabled:
				active_cols += 1
		if body.visible:
			var full_mi := body.get_node_or_null("BakedMesh") as MeshInstance3D
			var lod_mi := body.get_node_or_null("BakedMeshLOD") as MeshInstance3D
			if full_mi and full_mi.visible:
				full_vis += 1
			if lod_mi and lod_mi.visible:
				lod_vis += 1
	return {
		"cached_chunks": _baked_chunks.size(),
		"active_colliders": active_cols,
		"total_colliders": total_cols,
		"full_meshes_visible": full_vis,
		"lod_meshes_visible": lod_vis,
	}

func bake_initial_area(center: Vector3, voxel_tool, mesher, material: Material, radius_chunks: int = 2) -> void:
	set_streaming_active(true)
	var ccx := floori(center.x / float(CHUNK_XZ))
	var ccz := floori(center.z / float(CHUNK_XZ))
	for dz in range(-radius_chunks, radius_chunks + 1):
		for dx in range(-radius_chunks, radius_chunks + 1):
			_ensure_chunk_baked(Vector2i(ccx + dx, ccz + dz), voxel_tool, mesher, material, true)

func update_streaming(
	focus_pos: Vector3,
	voxel_tool,
	mesher,
	material: Material,
	radius_chunks: int = 5,
	max_bakes_per_frame: int = 2,
	physics_radius_chunks: int = 2
) -> void:
	if not _streaming_active or voxel_tool == null or mesher == null:
		return
	var ccx := floori(focus_pos.x / float(CHUNK_XZ))
	var ccz := floori(focus_pos.z / float(CHUNK_XZ))
	var evict_radius: int = radius_chunks + 2
	var col_evict_radius: int = physics_radius_chunks + 1

	var to_evict: Array[Vector2i] = []
	for coords: Vector2i in _baked_chunks.keys():
		var body: StaticBody3D = _baked_chunks[coords]
		if not is_instance_valid(body):
			to_evict.append(coords)
			continue
		var dist: int = maxi(abs(coords.x - ccx), abs(coords.y - ccz))
		if dist > evict_radius:
			to_evict.append(coords)
			continue
		var in_view: bool = dist <= radius_chunks
		var in_phys: bool = dist <= physics_radius_chunks
		body.visible = in_view
		_update_chunk_lod_and_collider(body, in_phys, dist > col_evict_radius)

	for coords in to_evict:
		var old_b: StaticBody3D = _baked_chunks.get(coords, null)
		_baked_chunks.erase(coords)
		_dirty_chunks.erase(coords)
		_free_chunk_body(old_b)

	var bakes_done := 0
	for r in range(0, radius_chunks + 1):
		var need_full: bool = r <= physics_radius_chunks
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dz) != r:
					continue
				var coords := Vector2i(ccx + dx, ccz + dz)
				var existing: StaticBody3D = _baked_chunks.get(coords, null)
				var dirty: bool = _dirty_chunks.has(coords)
				var missing_tier: bool = existing == null or not is_instance_valid(existing) or (
					(need_full and not bool(existing.get_meta("has_full", false)))
					or (not need_full and not bool(existing.get_meta("has_lod", false)))
				)
				if dirty or missing_tier:
					if _ensure_chunk_baked(coords, voxel_tool, mesher, material, need_full):
						bakes_done += 1
						if bakes_done >= max_bakes_per_frame:
							return

func _update_chunk_lod_and_collider(body: StaticBody3D, in_phys: bool, evict_collider: bool) -> void:
	var full_mi := body.get_node_or_null("BakedMesh") as MeshInstance3D
	var lod_mi := body.get_node_or_null("BakedMeshLOD") as MeshInstance3D
	var cs := body.get_node_or_null("BakedCol") as CollisionShape3D

	if evict_collider:
		if cs:
			body.remove_child(cs)
			cs.free()
	else:
		if in_phys and cs == null and full_mi != null and full_mi.mesh != null:
			cs = CollisionShape3D.new()
			cs.name = "BakedCol"
			cs.shape = full_mi.mesh.create_trimesh_shape()
			body.add_child(cs)
		if cs:
			cs.disabled = not in_phys

	if in_phys:
		if full_mi:
			full_mi.visible = true
		if lod_mi:
			lod_mi.visible = false
	else:
		if lod_mi:
			lod_mi.visible = true
			if full_mi:
				full_mi.visible = false
		elif full_mi:
			full_mi.visible = true

func _ensure_chunk_baked(coords: Vector2i, voxel_tool, mesher, material: Material, need_full: bool) -> bool:
	if voxel_tool == null or mesher == null or not ClassDB.class_exists("VoxelBuffer"):
		return false

	var dirty: bool = _dirty_chunks.has(coords)
	var existing: StaticBody3D = _baked_chunks.get(coords, null)
	if existing != null and not is_instance_valid(existing):
		_baked_chunks.erase(coords)
		existing = null

	if existing != null and not dirty:
		var has_tier: bool = bool(existing.get_meta("has_full" if need_full else "has_lod", false))
		if has_tier:
			existing.visible = true
			_update_chunk_lod_and_collider(existing, need_full, false)
			return false

	var min_pad: int = int(mesher.call("get_minimum_padding"))
	var max_pad: int = int(mesher.call("get_maximum_padding"))
	_ensure_buffers(min_pad, max_pad)

	var origin_i := Vector3i(coords.x * CHUNK_XZ, MIN_Y, coords.y * CHUNK_XZ)
	var mats: Array[Material] = []
	if material:
		mats.append(material)

	var built_mesh: Mesh = null
	if need_full:
		var box := AABB(Vector3(origin_i), Vector3(CHUNK_XZ, SIZE_Y, CHUNK_XZ))
		if not voxel_tool.call("is_area_editable", box):
			return false
		voxel_tool.call("copy", origin_i - Vector3i(min_pad, min_pad, min_pad), _buf, 1 << 1)
		built_mesh = mesher.call("build_mesh", _buf, mats, {})
	else:
		var lod_origin := origin_i - Vector3i(min_pad * 2, min_pad * 2, min_pad * 2)
		var lod_box := AABB(Vector3(lod_origin), Vector3(_lod_src_size))
		if not voxel_tool.call("is_area_editable", lod_box):
			return false
		voxel_tool.call("copy", lod_origin, _lod_src_buf, 1 << 1)
		_lod_src_buf.call("downscale_to", _lod_dst_buf, Vector3i.ZERO, _lod_src_size, Vector3i.ZERO)
		built_mesh = mesher.call("build_mesh", _lod_dst_buf, mats, {})

	if dirty and existing != null:
		_baked_chunks.erase(coords)
		_free_chunk_body(existing)
		existing = null
	_dirty_chunks.erase(coords)

	if built_mesh == null or built_mesh.get_surface_count() == 0:
		return false

	var body: StaticBody3D = existing
	if body == null:
		body = StaticBody3D.new()
		body.name = "BakedChunk_%d_%d" % [coords.x, coords.y]
		body.position = Vector3(origin_i)
		body.add_to_group("terrain")
		add_child(body)
		_baked_chunks[coords] = body

	if need_full:
		_attach_full_mesh_and_collider(body, built_mesh, material)
	else:
		_attach_lod_mesh(body, built_mesh, material)
	_update_chunk_lod_and_collider(body, need_full, not need_full)
	return true

func _attach_full_mesh_and_collider(body: StaticBody3D, mesh: Mesh, material: Material) -> void:
	var full_mi := body.get_node_or_null("BakedMesh") as MeshInstance3D
	if full_mi == null:
		full_mi = MeshInstance3D.new()
		full_mi.name = "BakedMesh"
		body.add_child(full_mi)
	full_mi.mesh = mesh
	if material:
		full_mi.material_override = material

	var cs := body.get_node_or_null("BakedCol") as CollisionShape3D
	if cs == null:
		cs = CollisionShape3D.new()
		cs.name = "BakedCol"
		body.add_child(cs)
	cs.shape = mesh.create_trimesh_shape()
	cs.disabled = false
	body.set_meta("has_full", true)

func _attach_lod_mesh(body: StaticBody3D, mesh: Mesh, material: Material) -> void:
	var lod_mi := body.get_node_or_null("BakedMeshLOD") as MeshInstance3D
	if lod_mi == null:
		lod_mi = MeshInstance3D.new()
		lod_mi.name = "BakedMeshLOD"
		lod_mi.scale = Vector3(2.0, 2.0, 2.0)
		body.add_child(lod_mi)
	lod_mi.mesh = mesh
	if material:
		lod_mi.material_override = material
	body.set_meta("has_lod", true)

func _ensure_buffers(min_pad: int, max_pad: int) -> void:
	var pad_key := Vector2i(min_pad, max_pad)
	if _buf != null and _lod_src_buf != null and _lod_dst_buf != null and _cached_pad_key == pad_key:
		return
	var pad_sum: int = min_pad + max_pad
	_buf = ClassDB.instantiate("VoxelBuffer")
	_buf.call("create", CHUNK_XZ + pad_sum, SIZE_Y + pad_sum, CHUNK_XZ + pad_sum)
	_lod_src_size = Vector3i(CHUNK_XZ + pad_sum * 2, SIZE_Y + pad_sum * 2, CHUNK_XZ + pad_sum * 2)
	_lod_src_buf = ClassDB.instantiate("VoxelBuffer")
	_lod_src_buf.call("create", _lod_src_size.x, _lod_src_size.y, _lod_src_size.z)
	_lod_dst_buf = ClassDB.instantiate("VoxelBuffer")
	_lod_dst_buf.call("create", CHUNK_XZ / 2 + pad_sum, SIZE_Y / 2 + pad_sum, CHUNK_XZ / 2 + pad_sum)
	_cached_pad_key = pad_key

func _free_chunk_body(body: StaticBody3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if body.get_parent():
		body.get_parent().remove_child(body)
	body.free()
