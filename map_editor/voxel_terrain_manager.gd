#==============================================================================
# Archivo: res://map_editor/voxel_terrain_manager.gd
# Descripción: Gestor de terreno volumétrico basado en zylann.voxel (VoxelLodTerrain +
#              Transvoxel SDF) con pinceles de escultura (Añadir, Cavar, Suavizar,
#              Aplanar), shader triplanar por pendiente y colisiones automáticas.
#==============================================================================
class_name VoxelTerrainManager
extends Node3D

signal terrain_ready()
signal terrain_cleared()

enum BrushMode { ELEVATE = 0, DIG = 1, SMOOTH = 2, FLATTEN = 3 }

const BRUSH_NAMES := {
	BrushMode.ELEVATE: "⬆ Añadir",
	BrushMode.DIG:     "⬇ Cavar",
	BrushMode.SMOOTH:  "〰️ Suavizar",
	BrushMode.FLATTEN: "▬ Aplanar",
}

const MineralVeinScript = preload("res://map_editor/mineral_vein_builder.gd")
const BakedChunkLoaderScript = preload("res://map_editor/voxel_baked_chunk_loader.gd")
const SESSION_DB_PATH: String = "user://maps/_active_voxel_session.sqlite"

var world_seed: int = 1337
var _use_noise: bool = false
var _terrain: Node3D = null        # VoxelTerrain
var _viewer: Node3D = null         # VoxelViewer
var _voxel_tool = null             # VoxelToolTerrain
var _stream = null                 # VoxelStreamSQLite
var _material: ShaderMaterial = null
var _viewer_anchor: Vector3 = Vector3.ZERO
var _has_custom_anchor: bool = false
var _vein_container: Node3D = null
var _vein_records: Array[Dictionary] = []
var _baked_loader = null
var _is_baked_drive_mode: bool = false

static func is_voxel_addon_available() -> bool:
	return ClassDB.class_exists("VoxelTerrain") and ClassDB.class_exists("VoxelMesherTransvoxel")

func _ready() -> void:
	_material = _create_triplanar_material()

func set_viewer_anchor(pos: Vector3) -> void:
	_has_custom_anchor = true
	if _viewer_anchor.distance_squared_to(pos) > 256.0: # Histéresis de 16m para evitar thrashing
		_viewer_anchor = Vector3(pos.x, 0.0, pos.z)
		if _viewer != null and is_instance_valid(_viewer):
			_viewer.global_position = _viewer_anchor

func clear_viewer_anchor() -> void:
	_has_custom_anchor = false

func _process(_delta: float) -> void:
	if _viewer != null and is_instance_valid(_viewer) and is_inside_tree():
		if not _has_custom_anchor:
			var cam := get_viewport().get_camera_3d() if get_viewport() else null
			if cam != null:
				var target_p := Vector3(cam.global_position.x, 0.0, cam.global_position.z)
				if _viewer.global_position.distance_squared_to(target_p) > 256.0:
					_viewer.global_position = target_p
	if _is_baked_drive_mode and _baked_loader != null and has_terrain() and is_inside_tree():
		var cam := get_viewport().get_camera_3d() if get_viewport() else null
		var focus := cam.global_position if cam != null else _viewer_anchor
		_baked_loader.update_streaming(focus, _voxel_tool, _terrain.get("mesher"), _material, 5, 2)

func _exit_tree() -> void:
	cleanup()

func has_terrain() -> bool:
	return _terrain != null and is_instance_valid(_terrain)

func is_using_noise() -> bool:
	return _use_noise

func ensure_editable_base() -> void:
	if has_terrain():
		return
	_clear_session_db()
	_build_terrain(false, world_seed, 0.0, SESSION_DB_PATH)

func generate_world(seed_val: int, amplitude: float = 16.0) -> void:
	world_seed = seed_val
	_clear_session_db()
	_build_terrain(true, seed_val, amplitude, SESSION_DB_PATH)
	_schedule_procedural_veins(seed_val)

func _clear_session_db() -> void:
	cleanup()
	if FileAccess.file_exists(SESSION_DB_PATH):
		DirAccess.remove_absolute(SESSION_DB_PATH)

func save_to_sqlite(db_path: String) -> bool:
	if not has_terrain() or not ClassDB.class_exists("VoxelStreamSQLite"):
		return false
	DirAccess.make_dir_recursive_absolute("user://maps")
	var tracker = _terrain.call("save_modified_blocks")
	# No bloquear el hilo principal con OS.delay_msec; volcar en el siguiente frame si sigue pendiente
	if tracker != null and not tracker.call("is_complete") and is_inside_tree():
		_copy_when_complete(tracker, db_path)
		return true
	return _copy_session_db(db_path)

func _copy_when_complete(tracker, db_path: String) -> void:
	var frames := 0
	while tracker != null and not tracker.call("is_complete") and frames < 120 and is_inside_tree():
		await get_tree().process_frame
		frames += 1
	_copy_session_db(db_path)

func _copy_session_db(db_path: String) -> bool:
	if db_path == SESSION_DB_PATH:
		return FileAccess.file_exists(db_path)
	if not FileAccess.file_exists(SESSION_DB_PATH):
		return false
	var bytes := FileAccess.get_file_as_bytes(SESSION_DB_PATH)
	if bytes.is_empty():
		return false
	var f := FileAccess.open(db_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true

func load_from_sqlite(db_path: String, use_noise: bool, seed_val: int, amplitude: float = 16.0) -> void:
	world_seed = seed_val
	_clear_session_db()
	if db_path != "" and FileAccess.file_exists(db_path):
		DirAccess.copy_absolute(db_path, SESSION_DB_PATH)
	_build_terrain(use_noise, seed_val, amplitude, SESSION_DB_PATH)

func clear_world() -> void:
	cleanup()
	terrain_cleared.emit()

func cleanup() -> void:
	_is_baked_drive_mode = false
	if _baked_loader != null and is_instance_valid(_baked_loader):
		_baked_loader.clear_cache()
	clear_veins()
	_voxel_tool = null
	_stream = null
	if _viewer != null and is_instance_valid(_viewer):
		if _viewer.get_parent():
			_viewer.get_parent().remove_child(_viewer)
		_viewer.free()
	_viewer = null
	if _terrain != null and is_instance_valid(_terrain):
		if _terrain.get_parent():
			_terrain.get_parent().remove_child(_terrain)
		_terrain.free()
	_terrain = null

func _build_terrain(use_noise: bool, seed_val: int, amplitude: float, db_path: String = "") -> void:
	cleanup()
	if not is_voxel_addon_available():
		push_warning("VoxelTerrainManager: addon zylann.voxel no disponible.")
		return
	_use_noise = use_noise

	_terrain = ClassDB.instantiate("VoxelTerrain")
	_terrain.name = "VoxelTerrain"
	_terrain.set("bounds", AABB(Vector3(-1024.0, -128.0, -1024.0), Vector3(2048.0, 384.0, 2048.0)))
	_terrain.set("max_view_distance", 256)
	_terrain.set("generate_collisions", true)
	_terrain.set("automatic_loading_enabled", true)
	_terrain.add_to_group("terrain")
	if _material:
		_terrain.set("material_override", _material)

	if db_path != "" and ClassDB.class_exists("VoxelStreamSQLite"):
		DirAccess.make_dir_recursive_absolute("user://maps")
		_stream = ClassDB.instantiate("VoxelStreamSQLite")
		_stream.set("database_path", db_path)
		_terrain.set("stream", _stream)

	var mesher = ClassDB.instantiate("VoxelMesherTransvoxel")
	_terrain.set("mesher", mesher)

	if use_noise:
		var gen = ClassDB.instantiate("VoxelGeneratorNoise2D")
		var noise := FastNoiseLite.new()
		noise.seed = seed_val
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 3
		noise.frequency = 0.008
		gen.set("noise", noise)
		gen.set("height_start", -amplitude * 0.45)
		gen.set("height_range", amplitude * 1.4)
		_terrain.set("generator", gen)
	else:
		var flat = ClassDB.instantiate("VoxelGeneratorFlat")
		flat.set("channel", 1) # CHANNEL_SDF
		flat.set("height", 0.0)
		_terrain.set("generator", flat)

	add_child(_terrain)

	_viewer = ClassDB.instantiate("VoxelViewer")
	_viewer.name = "VoxelViewer"
	_viewer.set("view_distance", 256)
	add_child(_viewer)
	_viewer.global_position = _viewer_anchor

	_voxel_tool = _terrain.call("get_voxel_tool")
	terrain_ready.emit()

func apply_brush(
	brush_mode: int,
	world_pos: Vector3,
	radius: float,
	strength: float = 1.0,
	flatten_target_y: float = 0.0
) -> bool:
	ensure_editable_base()
	if _voxel_tool == null:
		return false

	var r := clampf(radius, 1.5, 28.0)
	# sdf_strength = 1.0 evita cortes planos en límites de chunk 16m al usar VoxelGeneratorFlat
	_voxel_tool.set("sdf_strength", 1.0)

	match brush_mode:
		BrushMode.ELEVATE:
			_voxel_tool.set("mode", 0) # VoxelTool.MODE_ADD
			_voxel_tool.call("do_sphere", world_pos, r)
		BrushMode.DIG:
			_voxel_tool.set("mode", 1) # VoxelTool.MODE_REMOVE
			_voxel_tool.call("do_sphere", world_pos, r)
		BrushMode.SMOOTH:
			var sm_str := clampf(strength, 0.05, 1.0)
			var blur_r: int = 1 if sm_str <= 0.65 else 2
			_voxel_tool.set("sdf_strength", sm_str)
			_voxel_tool.call("smooth_sphere", world_pos, r, blur_r)
		BrushMode.FLATTEN:
			_apply_flatten_brush(world_pos, r, clampf(strength * 0.35, 0.15, 0.85), flatten_target_y)
		_:
			return false
	if _baked_loader != null:
		_baked_loader.mark_dirty_region(world_pos, r)
	return true

func _apply_flatten_brush(center: Vector3, radius: float, alpha: float, target_y: float) -> void:
	# Ajusta el SDF hacia el plano horizontal y = target_y dentro de la esfera de pincel.
	_voxel_tool.set("channel", 1) # CHANNEL_SDF
	var r_i := ceili(radius)
	var cx := roundi(center.x)
	var cy := roundi(target_y)
	var cz := roundi(center.z)
	var r_sq := radius * radius
	var y_span := mini(r_i, 8)
	for x in range(cx - r_i, cx + r_i + 1):
		for z in range(cz - r_i, cz + r_i + 1):
			var dx := float(x) - center.x
			var dz := float(z) - center.z
			var dist_xz_sq := dx * dx + dz * dz
			if dist_xz_sq > r_sq:
				continue
			var falloff := 1.0 - sqrt(dist_xz_sq) / radius
			var w := clampf(alpha * falloff, 0.05, 1.0)
			for y in range(cy - y_span, cy + y_span + 1):
				var pos := Vector3i(x, y, z)
				var cur_sdf: float = _voxel_tool.call("get_voxel_f", pos)
				var desired_sdf := float(y) - target_y
				_voxel_tool.call("set_voxel_f", pos, lerpf(cur_sdf, desired_sdf, w))

func raycast(origin: Vector3, direction: Vector3, max_distance: float = 600.0) -> Dictionary:
	if _voxel_tool != null:
		var hit = _voxel_tool.call("raycast", origin, direction.normalized(), max_distance)
		if hit != null:
			var pos: Vector3 = hit.get("position")
			return { "hit": true, "position": pos }
	return { "hit": false, "position": Vector3.ZERO }

func get_height_at(wx: float, wz: float) -> float:
	if not has_terrain():
		return 0.0
	if is_inside_tree():
		var space := get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(wx, 120.0, wz), Vector3(wx, -120.0, wz))
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				return float(hit["position"].y)
	var vhit := raycast(Vector3(wx, 120.0, wz), Vector3.DOWN, 240.0)
	if vhit["hit"]:
		return float(vhit["position"].y)
	return 0.0

func get_terrain_only_height_at(wx: float, wz: float) -> float:
	if not has_terrain():
		return 0.0
	var vhit := raycast(Vector3(wx, 120.0, wz), Vector3.DOWN, 260.0)
	if vhit["hit"]:
		return float(vhit["position"].y)
	return 0.0

func carve_tunnel_bore(world_pos: Vector3, radius: float) -> void:
	if not has_terrain() or _voxel_tool == null:
		return
	ensure_editable_base()
	_voxel_tool.set("sdf_strength", 1.0)
	_voxel_tool.set("mode", 1) # VoxelTool.MODE_REMOVE
	_voxel_tool.call("do_sphere", world_pos, clampf(radius, 2.5, 10.0))
	if _baked_loader != null:
		_baked_loader.mark_dirty_region(world_pos, radius)

func get_material() -> ShaderMaterial:
	return _material

func _create_triplanar_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform sampler2D u_biome_splat : filter_linear, repeat_disable;
uniform float u_splat_world_min = -512.0;
uniform float u_splat_world_size = 1024.0;

varying vec3 v_world_pos;
varying vec3 v_world_norm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float slope = clamp(v_world_norm.y, 0.0, 1.0);
	float grid = sin(v_world_pos.x * 0.7) * cos(v_world_pos.z * 0.7) * 0.04;
	vec3 grass_col = vec3(0.24, 0.46, 0.21) + grid;
	vec3 dirt_col  = vec3(0.42, 0.31, 0.22) + grid * 0.6;
	vec3 rock_col  = vec3(0.35, 0.37, 0.40) + grid * 0.4;

	vec3 col = mix(rock_col, dirt_col, smoothstep(0.45, 0.75, slope));
	col = mix(col, grass_col, smoothstep(0.78, 0.92, slope));
	float rough = mix(0.92, 0.78, smoothstep(0.5, 0.9, slope));

	vec2 splat_uv = clamp((v_world_pos.xz - vec2(u_splat_world_min)) / u_splat_world_size, vec2(0.0), vec2(1.0));
	vec4 sp = texture(u_biome_splat, splat_uv);
	float sp_sum = sp.r + sp.g + sp.b + sp.a;
	if (sp_sum > 0.01) {
		vec3 mud_col    = vec3(0.20, 0.13, 0.08) + grid * 0.35;
		vec3 p_grass    = vec3(0.20, 0.44, 0.16) + grid;
		vec3 p_dirt     = vec3(0.48, 0.33, 0.20) + grid * 0.6;
		vec3 gravel_col = vec3(0.46, 0.45, 0.43) + grid * 1.1;
		vec3 painted_col = (mud_col * sp.r + p_grass * sp.g + p_dirt * sp.b + gravel_col * sp.a) / sp_sum;
		float w = smoothstep(0.05, 0.45, clamp(sp_sum, 0.0, 1.0));
		col = mix(col, painted_col, w);
		float painted_rough = (0.36 * sp.r + 0.82 * sp.g + 0.88 * sp.b + 0.96 * sp.a) / sp_sum;
		rough = mix(rough, painted_rough, w);
	}

	ALBEDO = col;
	ROUGHNESS = rough;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat

# ─── Vetas Minerales en Terreno Voxel ─────────────────────────────────────────
func _ensure_vein_container() -> void:
	if _vein_container == null or not is_instance_valid(_vein_container):
		_vein_container = Node3D.new()
		_vein_container.name = "VoxelMineralVeins"
		add_child(_vein_container)

func place_mineral_vein(world_pos: Vector3, ore_id: StringName) -> StaticBody3D:
	ensure_editable_base()
	_ensure_vein_container()
	var vein := MineralVeinScript.create_vein_node(ore_id, world_pos, int(world_pos.x * 13.0 + world_pos.z * 29.0))
	_vein_container.add_child(vein)
	_vein_records.append({ "x": world_pos.x, "y": world_pos.y, "z": world_pos.z, "ore": String(ore_id), "node": vein })
	return vein

func _schedule_procedural_veins(seed_val: int) -> void:
	if not is_inside_tree():
		return
	var mn := FastNoiseLite.new()
	mn.seed = seed_val + 9973
	mn.noise_type = FastNoiseLite.TYPE_SIMPLEX
	mn.frequency = 0.02
	# Esperar brevemente a que los chunks iniciales generen colisión
	await get_tree().create_timer(0.35).timeout
	if not has_terrain():
		return
	for gz in range(-120, 121, 24):
		for gx in range(-120, 121, 24):
			var norm_n := (mn.get_noise_2d(float(gx), float(gz)) + 1.0) * 0.5
			if norm_n > 0.62:
				var y := get_height_at(float(gx), float(gz))
				var sel: int = absi(gx * 3 + gz * 7) % MineralVeinScript.ORE_TYPES.size()
				place_mineral_vein(Vector3(float(gx), y, float(gz)), MineralVeinScript.ORE_TYPES[sel])

func clear_veins() -> void:
	for rec in _vein_records:
		var n = rec.get("node")
		if n != null and is_instance_valid(n):
			if n.get_parent():
				n.get_parent().remove_child(n)
			n.free()
	_vein_records.clear()
	if _vein_container != null and is_instance_valid(_vein_container):
		if _vein_container.get_parent():
			_vein_container.get_parent().remove_child(_vein_container)
		_vein_container.free()
	_vein_container = null

func get_mineral_vein_count() -> int:
	return _vein_records.size()

func serialize_veins() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rec in _vein_records:
		var n = rec.get("node")
		if n != null and is_instance_valid(n):
			out.append({ "x": rec["x"], "y": rec["y"], "z": rec["z"], "ore": rec["ore"] })
	return out

func deserialize_veins(arr: Array) -> void:
	clear_veins()
	for item in arr:
		if item is Dictionary:
			var pos := Vector3(float(item.get("x", 0.0)), float(item.get("y", 0.0)), float(item.get("z", 0.0)))
			var ore := StringName(str(item.get("ore", "iron_ore")))
			place_mineral_vein(pos, ore)

# ─── Horneado Incremental por Chunks (Caché + Streaming en Conducción) ────────
func _ensure_baked_loader():
	if _baked_loader == null or not is_instance_valid(_baked_loader):
		_baked_loader = BakedChunkLoaderScript.new()
		_baked_loader.name = "VoxelBakedChunkLoader"
		add_child(_baked_loader)
	return _baked_loader

func bake_to_static_terrain(center: Vector3 = Vector3.ZERO) -> Node3D:
	if not has_terrain() or _voxel_tool == null:
		return null
	var loader = _ensure_baked_loader()
	_is_baked_drive_mode = true
	_terrain.visible = false
	_terrain.set("generate_collisions", false)
	loader.bake_initial_area(center, _voxel_tool, _terrain.get("mesher"), _material, 2)
	return loader

func unbake_static_terrain() -> void:
	_is_baked_drive_mode = false
	if _baked_loader != null and is_instance_valid(_baked_loader):
		_baked_loader.set_streaming_active(false)
	if _terrain != null and is_instance_valid(_terrain):
		_terrain.visible = true
		_terrain.set("generate_collisions", true)

func capture_region_buffer(world_pos: Vector3, radius: float) -> Dictionary:
	ensure_editable_base()
	if _voxel_tool == null or not ClassDB.class_exists("VoxelBuffer"):
		return {}
	var pad_r: int = ceili(radius) + 3
	var origin := Vector3i(floori(world_pos.x) - pad_r, floori(world_pos.y) - pad_r, floori(world_pos.z) - pad_r)
	var span: int = pad_r * 2 + 1
	var buf = ClassDB.instantiate("VoxelBuffer")
	buf.call("create", span, span, span)
	_voxel_tool.call("copy", origin, buf, 1 << 1)
	return { "origin": origin, "buffer": buf, "center": world_pos, "radius": radius }

func restore_region_buffer(snap: Dictionary) -> void:
	if _voxel_tool == null or snap.is_empty():
		return
	var buf = snap.get("buffer")
	if buf == null:
		return
	_voxel_tool.call("paste", snap["origin"], buf, 1 << 1)
	if _baked_loader != null:
		_baked_loader.mark_dirty_region(snap["center"], float(snap["radius"]))
