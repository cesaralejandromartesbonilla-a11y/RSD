#==============================================================================
# Archivo: res://driving/surface_material_detector.gd
# Descripción: Detector físico de superficie por rueda mediante raycast (Fase 7.6).
#              Traduce colisionadores ("road", "terrain", metadatos) a coeficientes
#              de fricción (mu) y resistencia a la rodadura (C_rr).
#==============================================================================
class_name SurfaceMaterialDetector
extends RefCounted

const SURFACE_PROPS: Dictionary = {
	"asphalt":     { "mu": 1.05, "crr": 0.012, "label": "🛣️ Asfalto" },
	"wet_asphalt": { "mu": 0.80, "crr": 0.015, "label": "🌧️ Asfalto Húmedo" },
	"dirt":        { "mu": 0.65, "crr": 0.035, "label": "🏜️ Tierra" },
	"grass":       { "mu": 0.45, "crr": 0.060, "label": "🌿 Hierba" },
	"gravel":      { "mu": 0.55, "crr": 0.045, "label": "🪨 Grava" },
	"mud":         { "mu": 0.35, "crr": 0.120, "label": "💩 Barro" }
}

const TIRE_SURFACE_MULT: Dictionary = {
	"slick":       { "asphalt": 1.15, "wet_asphalt": 0.72, "dirt": 0.70, "gravel": 0.65, "grass": 0.65, "mud": 0.45 },
	"street":      { "asphalt": 1.00, "wet_asphalt": 0.92, "dirt": 1.00, "gravel": 1.00, "grass": 1.00, "mud": 1.00 },
	"all_terrain": { "asphalt": 0.92, "wet_asphalt": 0.95, "dirt": 1.12, "gravel": 1.15, "grass": 1.10, "mud": 1.10 },
	"mud_terrain": { "asphalt": 0.85, "wet_asphalt": 0.90, "dirt": 1.15, "gravel": 1.12, "grass": 1.15, "mud": 1.45 },
	"track":       { "asphalt": 0.72, "wet_asphalt": 0.78, "dirt": 1.25, "gravel": 1.22, "grass": 1.28, "mud": 1.75 },
}

static func get_tire_surface_multiplier(compound: String, surface_type: String) -> float:
	var table: Dictionary = TIRE_SURFACE_MULT.get(compound, TIRE_SURFACE_MULT["street"])
	return float(table.get(surface_type, 1.0))

static var _biome_splat_map = null

static func set_biome_splat_map(splat) -> void:
	_biome_splat_map = splat

static func get_biome_splat_map():
	return _biome_splat_map

static func get_surface_properties(surface_type: String) -> Dictionary:
	return SURFACE_PROPS.get(surface_type, SURFACE_PROPS["dirt"]).duplicate()

static func detect_under_wheel(
	wheel: RigidBody3D,
	space_state: PhysicsDirectSpaceState3D,
	exclude_rids: Array[RID],
	ray_length: float = 0.90
) -> Dictionary:
	if wheel == null or not is_instance_valid(wheel) or not wheel.is_inside_tree() or space_state == null:
		return { "hit": false, "surface_type": "air", "mu": 1.0, "crr": 0.015, "label": "Aire" }

	var start := wheel.global_position
	var end := start + Vector3.DOWN * ray_length
	var query := PhysicsRayQueryParameters3D.create(start, end)
	query.exclude = exclude_rids
	var hit := space_state.intersect_ray(query)

	if hit.is_empty():
		return { "hit": false, "surface_type": "air", "mu": 1.0, "crr": 0.015, "label": "Aire" }

	var collider: Object = hit.get("collider")
	var st := "dirt"
	if collider is Node:
		var node := collider as Node
		if node.has_meta("surface_type"):
			st = str(node.get_meta("surface_type"))
		elif node.is_in_group("road"):
			st = "asphalt"
		elif node.is_in_group("terrain"):
			var painted_st: String = ""
			if _biome_splat_map != null and _biome_splat_map.has_method("get_surface_at"):
				var hp: Vector3 = hit.get("position", Vector3.ZERO)
				painted_st = str(_biome_splat_map.call("get_surface_at", hp.x, hp.z))
			if painted_st != "":
				st = painted_st
			else:
				var normal: Vector3 = hit.get("normal", Vector3.UP)
				st = "dirt" if normal.y < 0.85 else "grass"

	var props := get_surface_properties(st)
	if collider is Node and (collider as Node).has_meta("friction"):
		props["mu"] = float((collider as Node).get_meta("friction"))
	var tire_compound: String = str(wheel.get_meta("tire_compound", "street"))
	props["mu"] = clampf(float(props["mu"]) * get_tire_surface_multiplier(tire_compound, st), 0.18, 1.45)

	return {
		"hit": true,
		"surface_type": st,
		"mu": props["mu"],
		"crr": props["crr"],
		"label": props["label"]
	}

static func aggregate_vehicle_surface(
	wheel_bodies: Array[RigidBody3D],
	chassis: RigidBody3D
) -> Dictionary:
	if chassis == null or not is_instance_valid(chassis) or not chassis.is_inside_tree():
		return { "grounded": false, "avg_mu": 1.05, "avg_crr": 0.012, "dominant_type": "asphalt", "display": "🛣️ Asfalto (μ=1.05)" }

	var space_state := chassis.get_world_3d().direct_space_state
	var exclude: Array[RID] = [chassis.get_rid()]
	for wb in wheel_bodies:
		if is_instance_valid(wb):
			exclude.append(wb.get_rid())

	var mu_sum := 0.0
	var crr_sum := 0.0
	var hit_count := 0
	var last_type := "asphalt"
	var last_label := "🛣️ Asfalto"

	for wb in wheel_bodies:
		if not is_instance_valid(wb) or not wb.is_inside_tree():
			continue
		var res := detect_under_wheel(wb, space_state, exclude)
		if res["hit"]:
			hit_count += 1
			var mu: float = res["mu"]
			mu_sum += mu
			crr_sum += res["crr"]
			last_type = res["surface_type"]
			last_label = res["label"]
			if wb.physics_material_override == null:
				wb.physics_material_override = PhysicsMaterial.new()
			wb.physics_material_override.friction = clampf(mu * 1.10, 0.25, 1.35)

	if hit_count == 0:
		return { "grounded": false, "avg_mu": 1.0, "avg_crr": 0.012, "dominant_type": "air", "display": "☁️ Aire" }

	var avg_mu := mu_sum / float(hit_count)
	var avg_crr := crr_sum / float(hit_count)
	return {
		"grounded": true,
		"avg_mu": avg_mu,
		"avg_crr": avg_crr,
		"dominant_type": last_type,
		"display": "%s (μ=%.2f)" % [last_label, avg_mu]
	}
