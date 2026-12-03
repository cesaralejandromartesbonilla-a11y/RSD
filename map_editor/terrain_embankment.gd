#==============================================================================
# Archivo: res://map_editor/terrain_embankment.gd
# Descripción: Evaluador espacial de aplanado y terraplén (Road Embankment).
#              (Sprint 7.4 - Etapa 7).
#              Nivela el terreno bajo la huella de la carretera (Y_road - 0.05m)
#              e interpola taludes estables (<= 35°) mediante curva smoothstep.
#==============================================================================
class_name TerrainEmbankment
extends RefCounted

const DEFAULT_ROAD_HALF_WIDTH: float = 4.6     ## 3.0m carril + 1.0m arcén + 0.25m bordillo + margen
const DEFAULT_BLEND_WIDTH: float = 10.0        ## Ancho del talud de transición
const BASE_CLEARANCE_OFFSET: float = 0.05      ## Rebaje bajo cota spline (Y_road - 0.05m)
const MAX_REPOSE_TAN: float = 0.7002           ## tan(35°) para estabilidad de talud
const BAKE_STEP: float = 2.5                   ## Resolución de segmentos cacheados (m)

class BakedSegment extends RefCounted:
	var a: Vector3
	var b: Vector3
	var a_xz: Vector2
	var ab_xz: Vector2
	var len_sq_xz: float

class RoadCache extends RefCounted:
	var segments: Array[BakedSegment] = []
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF

var _road_caches: Array[RoadCache] = []
var road_half_width: float = DEFAULT_ROAD_HALF_WIDTH
var blend_width: float = DEFAULT_BLEND_WIDTH

## Pre-hornea las curvas Curve3D en segmentos cacheados para consulta rápida O(1) por AABB.
func set_curves(curves: Array[Curve3D]) -> void:
	_road_caches.clear()
	var pad := road_half_width + blend_width + 2.0

	for curve in curves:
		if curve == null or curve.get_baked_length() < 1.0:
			continue

		var cache := RoadCache.new()
		var total_len := curve.get_baked_length()
		var steps := maxi(2, int(ceil(total_len / BAKE_STEP)))
		var step_dist := total_len / float(steps)

		var prev_pt := curve.sample_baked(0.0, true)
		for i in range(1, steps + 1):
			var d := minf(float(i) * step_dist, total_len)
			var curr_pt := curve.sample_baked(d, true)

			var seg := BakedSegment.new()
			seg.a = prev_pt
			seg.b = curr_pt
			seg.a_xz = Vector2(prev_pt.x, prev_pt.z)
			seg.ab_xz = Vector2(curr_pt.x - prev_pt.x, curr_pt.z - prev_pt.z)
			seg.len_sq_xz = seg.ab_xz.length_squared()
			cache.segments.append(seg)

			cache.min_x = minf(cache.min_x, minf(prev_pt.x, curr_pt.x) - pad)
			cache.max_x = maxf(cache.max_x, maxf(prev_pt.x, curr_pt.x) + pad)
			cache.min_z = minf(cache.min_z, minf(prev_pt.z, curr_pt.z) - pad)
			cache.max_z = maxf(cache.max_z, maxf(prev_pt.z, curr_pt.z) + pad)

			prev_pt = curr_pt

		if not cache.segments.is_empty():
			_road_caches.append(cache)

## Retorna la distancia horizontal al eje de carretera más cercano y la cota de la vía.
func query_closest_road(world_x: float, world_z: float) -> Dictionary:
	var best_dist_sq := INF
	var best_road_y := 0.0
	var p_xz := Vector2(world_x, world_z)
	var max_range := road_half_width + blend_width
	var max_range_sq := max_range * max_range

	for cache in _road_caches:
		if world_x < cache.min_x or world_x > cache.max_x or world_z < cache.min_z or world_z > cache.max_z:
			continue

		for seg in cache.segments:
			var t := 0.0
			if seg.len_sq_xz > 0.0001:
				t = clampf((p_xz - seg.a_xz).dot(seg.ab_xz) / seg.len_sq_xz, 0.0, 1.0)
			var closest_xz := seg.a_xz + seg.ab_xz * t
			var d_sq := p_xz.distance_squared_to(closest_xz)
			if d_sq < best_dist_sq and d_sq <= max_range_sq:
				best_dist_sq = d_sq
				best_road_y = lerpf(seg.a.y, seg.b.y, t)

	if not is_finite(best_dist_sq):
		return {"near_road": false, "distance": INF, "road_y": 0.0}

	return {
		"near_road": true,
		"distance": sqrt(best_dist_sq),
		"road_y": best_road_y
	}

## Evalúa la altura final del terreno integrando la huella de carretera y taludes <= 35°.
func evaluate_height(world_x: float, world_z: float, natural_y: float) -> float:
	if _road_caches.is_empty():
		return natural_y

	var info := query_closest_road(world_x, world_z)
	if not info["near_road"]:
		return natural_y

	var dist: float = info["distance"]
	var road_y: float = info["road_y"]
	var base_y := road_y - BASE_CLEARANCE_OFFSET

	# 1. Bajo la huella de calzada y arcenes (d <= W_road): nivelado exacto
	if dist <= road_half_width:
		return base_y

	# 2. Zona de terraplén / corte (W_road < d <= W_road + W_blend): Hermite smoothstep
	var d_edge := dist - road_half_width
	var t_norm := clampf(d_edge / maxf(blend_width, 0.01), 0.0, 1.0)
	var smooth_t := t_norm * t_norm * (3.0 - 2.0 * t_norm)
	var blended := lerpf(base_y, natural_y, smooth_t)

	# Restricción física de ángulo de reposo <= 35° (sin acantilados verticales)
	var max_dy := d_edge * MAX_REPOSE_TAN
	return clampf(blended, base_y - max_dy, base_y + max_dy)

## Verifica si un punto del mundo cae dentro de la huella protegida de la carretera.
func is_on_road_footprint(world_x: float, world_z: float, extra_margin: float = 2.0) -> bool:
	if _road_caches.is_empty():
		return false
	var info := query_closest_road(world_x, world_z)
	if not info["near_road"]:
		return false
	return info["distance"] <= (road_half_width + extra_margin)
