## water_basin_baker.gd — Cocinado único (flood-fill 2D) de cuencas de agua.
## Mide un hueco excavado en el terreno una sola vez al colocar agua en modo
## FILL_BASIN y devuelve una máscara compacta + profundidades + volumen (m³)
## para que WaterVolume hornee un único ArrayMesh y resuelva query_at() en O(1)
## sin raycasts ni cálculos por frame.

class_name WaterBasinBaker
extends RefCounted

const DEFAULT_CELL_SIZE: float = 1.5
const DEFAULT_MAX_RADIUS: float = 48.0
const DEFAULT_MAX_CELLS: int = 4096
const RAY_UP_MARGIN: float = 24.0
const RAY_DOWN_LIMIT: float = 64.0
const RIM_DIRS: int = 16
const RIM_MAX_DIST: float = 45.0
const RIM_STEP: float = 1.5
const RIM_CLEARANCE: float = 0.12

## Estima la altura del borde más bajo alrededor de un punto clicado dentro de
## un hueco. Si el terreno sube alrededor en ≥ 80% de las direcciones, devuelve
## (rim_min - RIM_CLEARANCE); si está abierto, devuelve seed_pos.y + 1.0.
static func estimate_basin_level(
	space: PhysicsDirectSpaceState3D,
	seed_pos: Vector3,
	exclude: Array[RID] = []
) -> float:
	if space == null:
		return seed_pos.y + 1.0
	var rim_heights: Array[float] = []
	for i in RIM_DIRS:
		var ang: float = (TAU * float(i)) / float(RIM_DIRS)
		var dir := Vector2(cos(ang), sin(ang))
		var best_y: float = seed_pos.y
		var dist: float = RIM_STEP
		while dist <= RIM_MAX_DIST:
			var px: float = seed_pos.x + dir.x * dist
			var pz: float = seed_pos.z + dir.y * dist
			var ty: Variant = _sample_terrain_y(space, px, pz, seed_pos.y + RAY_UP_MARGIN, seed_pos.y - 12.0, exclude)
			if ty != null:
				var h: float = float(ty)
				if h > best_y:
					best_y = h
				elif best_y - seed_pos.y > 0.4 and h <= best_y + 0.08:
					# Alcanzó la meseta/labio del hueco en esta dirección
					break
			dist += RIM_STEP
		if best_y - seed_pos.y > 0.35:
			rim_heights.append(best_y)

	if rim_heights.size() < int(RIM_DIRS * 0.5):
		return seed_pos.y + 1.0
	rim_heights.sort()
	# Percentil 15 (robusto frente a una muesca aislada del pincel)
	var idx: int = clampi(int(float(rim_heights.size()) * 0.15), 0, rim_heights.size() - 1)
	return maxf(seed_pos.y + 0.15, rim_heights[idx] - RIM_CLEARANCE)

## Ejecuta un BFS 2D desde `seed_pos` contra el terreno para `level_y`.
## Devuelve un Dictionary listo para WaterVolume.apply_baked_basin().
static func bake_from_seed(
	space: PhysicsDirectSpaceState3D,
	seed_pos: Vector3,
	level_y: float,
	cell_size: float = DEFAULT_CELL_SIZE,
	max_radius: float = DEFAULT_MAX_RADIUS,
	max_cells: int = DEFAULT_MAX_CELLS,
	exclude: Array[RID] = []
) -> Dictionary:
	if space == null:
		return { "ok": false, "reason": "Sin espacio físico disponible." }
	var cs: float = maxf(cell_size, 0.5)
	var max_steps: int = maxi(1, int(ceil(max_radius / cs)))
	var top_y: float = level_y + RAY_UP_MARGIN
	var bot_y: float = level_y - RAY_DOWN_LIMIT

	var seed_ty: Variant = _sample_terrain_y(space, seed_pos.x, seed_pos.z, top_y, bot_y, exclude)
	if seed_ty == null or float(seed_ty) >= level_y:
		return {
			"ok": false,
			"reason": "El punto clicado no está por debajo del nivel Y=%.1fm." % level_y
		}

	var visited: Dictionary = {} # Vector2i -> float (depth > 0)
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	visited[Vector2i.ZERO] = level_y - float(seed_ty)
	var overflowed: bool = false

	var min_gx: int = 0
	var max_gx: int = 0
	var min_gz: int = 0
	var max_gz: int = 0
	var head: int = 0
	const DIRS: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
	]

	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for d in DIRS:
			var nxt: Vector2i = cur + d
			if visited.has(nxt):
				continue
			if absi(nxt.x) > max_steps or absi(nxt.y) > max_steps:
				overflowed = true
				continue
			var wx: float = seed_pos.x + float(nxt.x) * cs
			var wz: float = seed_pos.z + float(nxt.y) * cs
			var ty: Variant = _sample_terrain_y(space, wx, wz, top_y, bot_y, exclude)
			if ty == null:
				continue
			var depth: float = level_y - float(ty)
			if depth <= 0.02:
				continue
			if visited.size() >= max_cells:
				overflowed = true
				continue
			visited[nxt] = depth
			queue.append(nxt)
			min_gx = mini(min_gx, nxt.x)
			max_gx = maxi(max_gx, nxt.x)
			min_gz = mini(min_gz, nxt.y)
			max_gz = maxi(max_gz, nxt.y)

	var w: int = max_gx - min_gx + 1
	var h: int = max_gz - min_gz + 1
	var mask := PackedByteArray()
	mask.resize(w * h)
	mask.fill(0)
	var depths := PackedFloat32Array()
	depths.resize(w * h)
	depths.fill(0.0)

	var volume_m3: float = 0.0
	var max_depth: float = 0.0
	var cell_area: float = cs * cs
	for key in visited.keys():
		var gx: int = key.x - min_gx
		var gz: int = key.y - min_gz
		var idx: int = gz * w + gx
		var d_val: float = float(visited[key])
		mask[idx] = 1
		depths[idx] = d_val
		volume_m3 += d_val * cell_area
		max_depth = maxf(max_depth, d_val)

	var origin_xz := Vector2(
		seed_pos.x + (float(min_gx) - 0.5) * cs,
		seed_pos.z + (float(min_gz) - 0.5) * cs
	)
	return {
		"ok": true,
		"overflowed": overflowed,
		"origin_xz": origin_xz,
		"cell_size": cs,
		"w": w,
		"h": h,
		"mask": mask,
		"depths": depths,
		"level_y": level_y,
		"volume_m3": volume_m3,
		"cell_count": visited.size(),
		"max_depth": max_depth,
	}

static func _sample_terrain_y(
	space: PhysicsDirectSpaceState3D,
	x: float,
	z: float,
	top_y: float,
	bot_y: float,
	exclude: Array[RID]
) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, top_y, z), Vector3(x, bot_y, z))
	q.collide_with_areas = false
	q.collide_with_bodies = true
	if not exclude.is_empty():
		q.exclude = exclude
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return null
	return float((hit["position"] as Vector3).y)
