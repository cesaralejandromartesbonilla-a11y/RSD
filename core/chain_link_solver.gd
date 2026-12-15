## chain_link_solver.gd
## Solucionador de transmisión por cadena entre piñones PART_GEAR_CHAIN (305) coplanares.
## Valida coplanaridad, distancia y calcula relación de transmisión (mismo sentido de giro).

class_name ChainLinkSolver
extends RefCounted

const GearsAnalyzer = preload("res://core/gears_analyzer.gd")
const PartData = preload("res://core/part_data.gd")

const MIN_CHAIN_VOXELS: float = 2.5
const MAX_CHAIN_VOXELS: float = 36.0

class ChainLink:
	var sprocket_a: PartConfig
	var sprocket_b: PartConfig
	var ratio: float = 1.0
	var distance_m: float = 0.0
	var tension_limit_nm: float = 240.0

static func are_sprockets_chainable(a: PartConfig, b: PartConfig) -> bool:
	if a == null or b == null or a == b:
		return false
	if not PartData.is_gear(a.part_type) or not PartData.is_gear(b.part_type):
		return false
	if not GearsAnalyzer._same_axis(a.direction, b.direction):
		return false
	var axis_vec := GearsAnalyzer._direction_to_vec(a.direction)
	var delta := Vector3(b.position - a.position)
	# Deben ser coplanares en el plano perpendicular al eje de rotación
	if absf(delta.dot(axis_vec)) > 0.5:
		return false
	var dist_vox: float = delta.length()
	return dist_vox >= MIN_CHAIN_VOXELS and dist_vox <= MAX_CHAIN_VOXELS

static func are_wheels_trackable(a: PartConfig, b: PartConfig) -> bool:
	if a == null or b == null or a == b:
		return false
	if not PartData.is_wheel(a.part_type) or not PartData.is_wheel(b.part_type):
		return false
	if not GearsAnalyzer._same_axis(a.direction, b.direction):
		return false
	var axis_vec := GearsAnalyzer._direction_to_vec(a.direction)
	var delta := Vector3(b.position - a.position)
	if absf(delta.dot(axis_vec)) > 0.5:
		return false
	var dist_vox: float = delta.length()
	return dist_vox >= MIN_CHAIN_VOXELS and dist_vox <= MAX_CHAIN_VOXELS

static func resolve_links(all_configs: Array[PartConfig], explicit_pairs: Array) -> Array[ChainLink]:
	var by_pos: Dictionary = {}
	for c in all_configs:
		if PartData.is_gear(c.part_type):
			by_pos[c.position] = c

	var links: Array[ChainLink] = []
	var seen_keys: Dictionary = {}

	for pair in explicit_pairs:
		if not (pair is Dictionary):
			continue
		var pos_a: Vector3i = pair.get("a", Vector3i.ZERO)
		var pos_b: Vector3i = pair.get("b", Vector3i.ZERO)
		if not by_pos.has(pos_a) or not by_pos.has(pos_b):
			continue
		var sa: PartConfig = by_pos[pos_a]
		var sb: PartConfig = by_pos[pos_b]
		if not are_sprockets_chainable(sa, sb):
			continue
		var key: String = "%s->%s" % [str(pos_a), str(pos_b)]
		var rev_key: String = "%s->%s" % [str(pos_b), str(pos_a)]
		if seen_keys.has(key) or seen_keys.has(rev_key):
			continue
		seen_keys[key] = true

		var link := ChainLink.new()
		link.sprocket_a = sa
		link.sprocket_b = sb
		var ra: float = float(maxi(1, PartData.get_gear_radius(sa.part_type)))
		var rb: float = float(maxi(1, PartData.get_gear_radius(sb.part_type)))
		link.ratio = rb / ra
		link.distance_m = Vector3(sb.position - sa.position).length() * PartData.MICRO_CELL_SIZE
		links.append(link)

	return links
