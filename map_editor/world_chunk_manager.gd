#==============================================================================
# Archivo: res://map_editor/world_chunk_manager.gd
# Descripción: Administrador de streaming de chunks 64x64m con FastNoiseLite,
#              terraformado automático bajo carreteras (TerrainEmbankment) y
#              yacimientos minerales físicos (Sprint 7.4 / 7.5 - Etapa 7).
#==============================================================================
class_name WorldChunkManager
extends Node3D

signal chunk_loaded(coords: Vector2i)
signal chunk_unloaded(coords: Vector2i)
signal world_regenerated()

const EmbankmentScript = preload("res://map_editor/terrain_embankment.gd")
const MineralVeinScript = preload("res://map_editor/mineral_vein_builder.gd")
const ChunkMeshScript = preload("res://map_editor/terrain_chunk_mesh_builder.gd")

const CHUNK_SIZE: float = 64.0
const GRID_RES: int = 33
const CELL_STEP: float = CHUNK_SIZE / float(GRID_RES - 1)
const BASE_NOISE_FREQ: float = 0.005
const MINERAL_NOISE_FREQ: float = 0.02
const MINERAL_THRESHOLD: float = 0.65

class TerrainChunk extends RefCounted:
	var coords: Vector2i
	var node: Node3D
	var mesh_instance: MeshInstance3D
	var static_body: StaticBody3D
	var heights: PackedFloat32Array
	var veins: Array[StaticBody3D] = []

@export var world_seed: int = 1337
@export var height_amplitude: float = 12.0

var _terrain_noise: FastNoiseLite = null
var _mineral_noise: FastNoiseLite = null
var _embankment = null
var _chunks: Dictionary = {}
var _sculpt_deltas: Dictionary = {}
var _manual_veins: Array[Dictionary] = []
var _road_curves: Array[Curve3D] = []
var _terrain_material: ShaderMaterial = null

func get_terrain_material() -> ShaderMaterial:
	if _terrain_material == null:
		_terrain_material = ChunkMeshScript.create_terrain_material()
	return _terrain_material
var _collision_enabled: bool = true

func _init() -> void:
	_init_noise()
	_embankment = EmbankmentScript.new()

func _ready() -> void:
	if _terrain_material == null:
		_terrain_material = ChunkMeshScript.create_terrain_material()

func _init_noise() -> void:
	_terrain_noise = FastNoiseLite.new()
	_terrain_noise.seed = world_seed
	_terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_terrain_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_terrain_noise.fractal_octaves = 3
	_terrain_noise.frequency = BASE_NOISE_FREQ

	_mineral_noise = FastNoiseLite.new()
	_mineral_noise.seed = world_seed + 9973
	_mineral_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_mineral_noise.frequency = MINERAL_NOISE_FREQ

func set_seed(new_seed: int) -> void:
	world_seed = new_seed
	_terrain_noise.seed = world_seed
	_mineral_noise.seed = world_seed + 9973
	if not _chunks.is_empty():
		rebuild_all_chunks()

func set_road_curves(curves: Array[Curve3D]) -> void:
	_road_curves = curves.duplicate()
	_embankment.set_curves(_road_curves)
	if not _chunks.is_empty():
		rebuild_all_chunks()

func set_collision_enabled(enabled: bool) -> void:
	_collision_enabled = enabled
	for chunk: TerrainChunk in _chunks.values():
		if chunk.static_body and is_instance_valid(chunk.static_body):
			var cs := chunk.static_body.get_node_or_null("TerrainCollisionShape") as CollisionShape3D
			if cs:
				cs.disabled = not enabled

func ensure_editable_base(center: Vector3 = Vector3.ZERO, radius_chunks: int = 1) -> void:
	if _chunks.is_empty():
		update_streaming(center, radius_chunks)

func is_on_road_footprint(wx: float, wz: float) -> bool:
	return _embankment.is_on_road_footprint(wx, wz, 2.5)

func get_natural_height_at(wx: float, wz: float) -> float:
	var n_val := _terrain_noise.get_noise_2d(wx, wz)
	var base_y := n_val * height_amplitude
	var key := Vector2i(roundi(wx / CELL_STEP), roundi(wz / CELL_STEP))
	if _sculpt_deltas.has(key):
		base_y += _sculpt_deltas[key]
	return base_y

func get_height_at(wx: float, wz: float) -> float:
	return _embankment.evaluate_height(wx, wz, get_natural_height_at(wx, wz))

func generate_chunk(cx: int, cz: int) -> TerrainChunk:
	var coords := Vector2i(cx, cz)
	if _chunks.has(coords):
		unload_chunk(coords)
	if _terrain_material == null:
		_terrain_material = ChunkMeshScript.create_terrain_material()

	var chunk := TerrainChunk.new()
	chunk.coords = coords
	chunk.node = Node3D.new()
	chunk.node.name = "Chunk_%d_%d" % [cx, cz]
	var origin_x := float(cx) * CHUNK_SIZE
	var origin_z := float(cz) * CHUNK_SIZE
	chunk.node.position = Vector3(origin_x, 0.0, origin_z)

	var heights := PackedFloat32Array(); heights.resize(GRID_RES * GRID_RES)
	var verts := PackedVector3Array(); verts.resize(GRID_RES * GRID_RES)
	var normals := PackedVector3Array(); normals.resize(GRID_RES * GRID_RES)

	for iz in range(GRID_RES):
		var lz := float(iz) * CELL_STEP
		var wz := origin_z + lz
		for ix in range(GRID_RES):
			var lx := float(ix) * CELL_STEP
			var wx := origin_x + lx
			var idx := iz * GRID_RES + ix
			var y := get_height_at(wx, wz)
			heights[idx] = y
			verts[idx] = Vector3(lx, y, lz)
			normals[idx] = _compute_analytical_normal(wx, wz)

	chunk.heights = heights
	var mesh := ChunkMeshScript.build_chunk_mesh(verts, normals, origin_x, origin_z, GRID_RES)
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	mi.material_override = _terrain_material
	chunk.mesh_instance = mi
	chunk.node.add_child(mi)

	var sb := StaticBody3D.new()
	sb.name = "TerrainStaticBody"
	sb.add_to_group("terrain")
	sb.set_meta("surface_type", "grass")
	sb.set_meta("friction", 0.45)

	var col_shape := ConcavePolygonShape3D.new()
	col_shape.set_faces(mesh.get_faces())
	var col_node := CollisionShape3D.new()
	col_node.name = "TerrainCollisionShape"
	col_node.shape = col_shape
	col_node.disabled = not _collision_enabled
	sb.add_child(col_node)
	chunk.static_body = sb
	chunk.node.add_child(sb)

	_spawn_mineral_veins(chunk, origin_x, origin_z)
	add_child(chunk.node)
	_chunks[coords] = chunk
	chunk_loaded.emit(coords)
	return chunk

func _compute_analytical_normal(wx: float, wz: float) -> Vector3:
	var eps := 0.5
	var hL := get_height_at(wx - eps, wz)
	var hR := get_height_at(wx + eps, wz)
	var hD := get_height_at(wx, wz - eps)
	var hU := get_height_at(wx, wz + eps)
	return Vector3(hL - hR, 2.0 * eps, hD - hU).normalized()

func _spawn_mineral_veins(chunk: TerrainChunk, origin_x: float, origin_z: float) -> void:
	for iz in range(4):
		var lz := 8.0 + float(iz) * 16.0
		var wz := origin_z + lz
		for ix in range(4):
			var lx := 8.0 + float(ix) * 16.0
			var wx := origin_x + lx
			var norm_n := (_mineral_noise.get_noise_2d(wx, wz) + 1.0) * 0.5
			if norm_n > MINERAL_THRESHOLD and not _embankment.is_on_road_footprint(wx, wz, 2.5):
				var y := get_height_at(wx, wz)
				var selector: int = absi(roundi(wx * 3.0 + wz * 7.0)) % MineralVeinScript.ORE_TYPES.size()
				var ore_id: StringName = MineralVeinScript.ORE_TYPES[selector]
				var vein := MineralVeinScript.create_vein_node(ore_id, Vector3(lx, y, lz), int(wx * 31.0 + wz * 17.0))
				chunk.node.add_child(vein)
				chunk.veins.append(vein)

	for mv in _manual_veins:
		var mx: float = mv["x"]
		var mz: float = mv["z"]
		if mx >= origin_x and mx < origin_x + CHUNK_SIZE and mz >= origin_z and mz < origin_z + CHUNK_SIZE:
			var my := get_height_at(mx, mz)
			var vein := MineralVeinScript.create_vein_node(StringName(mv["ore"]), Vector3(mx - origin_x, my, mz - origin_z), int(mx * 13.0 + mz * 29.0))
			chunk.node.add_child(vein)
			chunk.veins.append(vein)

func place_manual_mineral_vein(world_pos: Vector3, ore_id: StringName) -> StaticBody3D:
	if is_on_road_footprint(world_pos.x, world_pos.z):
		return null
	ensure_editable_base(world_pos, 1)
	_manual_veins.append({"x": world_pos.x, "z": world_pos.z, "ore": String(ore_id)})
	var cx := floori(world_pos.x / CHUNK_SIZE)
	var cz := floori(world_pos.z / CHUNK_SIZE)
	var coords := Vector2i(cx, cz)
	if _chunks.has(coords):
		var chunk: TerrainChunk = _chunks[coords]
		var ox := float(cx) * CHUNK_SIZE
		var oz := float(cz) * CHUNK_SIZE
		var y := get_height_at(world_pos.x, world_pos.z)
		var vein := MineralVeinScript.create_vein_node(ore_id, Vector3(world_pos.x - ox, y, world_pos.z - oz), int(world_pos.x * 13.0 + world_pos.z * 29.0))
		chunk.node.add_child(vein)
		chunk.veins.append(vein)
		return vein
	return null

func unload_chunk(coords: Vector2i) -> void:
	if not _chunks.has(coords):
		return
	var chunk: TerrainChunk = _chunks[coords]
	_chunks.erase(coords)
	if chunk.node != null and is_instance_valid(chunk.node):
		if chunk.node.get_parent() == self:
			remove_child(chunk.node)
		chunk.node.free()
	chunk_unloaded.emit(coords)

func update_streaming(focus_pos: Vector3, view_radius_chunks: int = 2) -> void:
	var cx := floori(focus_pos.x / CHUNK_SIZE)
	var cz := floori(focus_pos.z / CHUNK_SIZE)
	var to_unload: Array[Vector2i] = []
	for coords: Vector2i in _chunks.keys():
		if abs(coords.x - cx) > (view_radius_chunks + 1) or abs(coords.y - cz) > (view_radius_chunks + 1):
			to_unload.append(coords)
	for coords in to_unload:
		unload_chunk(coords)
	for dz in range(-view_radius_chunks, view_radius_chunks + 1):
		for dx in range(-view_radius_chunks, view_radius_chunks + 1):
			var c := Vector2i(cx + dx, cz + dz)
			if not _chunks.has(c):
				generate_chunk(c.x, c.y)

func rebuild_all_chunks() -> void:
	for c: Vector2i in _chunks.keys():
		generate_chunk(c.x, c.y)
	world_regenerated.emit()

func apply_sculpt_brush(world_pos: Vector3, radius: float, strength: float) -> void:
	ensure_editable_base(world_pos, 1)
	var min_gx := floori((world_pos.x - radius) / CELL_STEP)
	var max_gx := ceili((world_pos.x + radius) / CELL_STEP)
	var min_gz := floori((world_pos.z - radius) / CELL_STEP)
	var max_gz := ceili((world_pos.z + radius) / CELL_STEP)
	for gz in range(min_gz, max_gz + 1):
		for gx in range(min_gx, max_gx + 1):
			var wx := float(gx) * CELL_STEP
			var wz := float(gz) * CELL_STEP
			var dist := Vector2(wx - world_pos.x, wz - world_pos.z).length()
			if dist <= radius:
				var falloff := 1.0 - (dist / maxf(radius, 0.01))
				falloff = falloff * falloff * (3.0 - 2.0 * falloff)
				var key := Vector2i(gx, gz)
				_sculpt_deltas[key] = _sculpt_deltas.get(key, 0.0) + strength * falloff
	var min_cx := floori((world_pos.x - radius - CELL_STEP) / CHUNK_SIZE)
	var max_cx := floori((world_pos.x + radius + CELL_STEP) / CHUNK_SIZE)
	var min_cz := floori((world_pos.z - radius - CELL_STEP) / CHUNK_SIZE)
	var max_cz := floori((world_pos.z + radius + CELL_STEP) / CHUNK_SIZE)
	for cz in range(min_cz, max_cz + 1):
		for cx in range(min_cx, max_cx + 1):
			var c := Vector2i(cx, cz)
			if _chunks.has(c):
				generate_chunk(c.x, c.y)

func get_loaded_chunk_count() -> int: return _chunks.size()
func get_all_mineral_veins() -> Array[StaticBody3D]:
	var all_veins: Array[StaticBody3D] = []
	for chunk: TerrainChunk in _chunks.values():
		for v in chunk.veins:
			if is_instance_valid(v): all_veins.append(v)
	return all_veins

func clear_all_chunks() -> void:
	for c: Vector2i in _chunks.keys(): unload_chunk(c)
	_sculpt_deltas.clear()
	_manual_veins.clear()

func serialize_world_edits() -> Dictionary:
	var deltas: Array = []
	for k: Vector2i in _sculpt_deltas.keys():
		if absf(_sculpt_deltas[k]) > 0.001:
			deltas.append({"gx": k.x, "gz": k.y, "dy": _sculpt_deltas[k]})
	return {"seed": world_seed, "amplitude": height_amplitude, "sculpt": deltas, "manual_veins": _manual_veins.duplicate()}

func deserialize_world_edits(data: Dictionary) -> void:
	_sculpt_deltas.clear()
	_manual_veins.clear()
	if data.has("amplitude"): height_amplitude = float(data["amplitude"])
	if data.has("sculpt") and data["sculpt"] is Array:
		for d in data["sculpt"]:
			_sculpt_deltas[Vector2i(int(d["gx"]), int(d["gz"]))] = float(d["dy"])
	if data.has("manual_veins") and data["manual_veins"] is Array:
		for v in data["manual_veins"]:
			_manual_veins.append({"x": float(v["x"]), "z": float(v["z"]), "ore": str(v["ore"])})
	set_seed(int(data.get("seed", 1337)))
