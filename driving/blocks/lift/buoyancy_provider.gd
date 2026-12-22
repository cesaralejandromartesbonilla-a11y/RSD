## buoyancy_provider.gd — PART_BUOYANCY_FLOAT (387) — Track T2
##
## Empuje vertical sólo cuando el bloque está sumergido. `effect_radius` hace
## de radio de volumen sumergido (m) y `force_output` es el empuje a plena
## inmersión (N).
##
## ── Detección de agua (LIMITACIÓN DOCUMENTADA) ─────────────────────────────
## El proyecto NO expone un detector de agua de runtime reutilizable: sólo
## existe `BuoyancyValidator` (estático, sobre el grafo de piezas, sin mundo
## físico) y `SurfaceMaterialDetector` (superficies de rodadura: asfalto,
## tierra, hierba...; no conoce el agua). Por tanto la inmersión se estima
## geométricamente con dos raycasts contra colisionadores marcados como agua:
##
##   • meta "is_water" = true
##   • meta "surface_type" ∈ {water, sea, lake, river, ocean}
##   • o pertenecer al grupo "water"  (Area3D o StaticBody3D)
##
## Sonda 1 (hacia abajo, con áreas): si impacta un volumen de agua, el bloque
##   está por encima de la superficie → profundidad = radio − distancia.
## Sonda 2 (hacia arriba): si impacta agua, el bloque está sumergido bajo la
##   lámina → profundidad = distancia al impacto.
##
## La fracción sumergida es clamp(depth / radio, 0, 1) y el empuje
## `force_output * fracción`. Sin colisiones de agua en rango: ninguna fuerza.
## El damping hidrodinámico lateral queda fuera de alcance (ver reporte).

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")
const WaterVolumeScript = preload("res://water/water_volume.gd")

const DEFAULT_RADIUS := 0.45
## Metadatos de superficie que cuentan como agua.
const WATER_TYPES: Array[String] = ["water", "sea", "lake", "river", "ocean"]
## Coeficiente de resistencia vertical en agua (amortiguación del oleaje).
const VERTICAL_DRAG := 1.1

var _max_force: float = 0.0
var _radius: float = DEFAULT_RADIUS

# Telemetría del último tick.
var _depth: float = 0.0
var _force_n: float = 0.0
var _active: bool = false

func get_provider_id() -> String:
	return "lift_buoyancy"

func setup(_ctx: Dictionary) -> void:
	var props := PartData.get_props(part_type)
	_max_force = maxf(props.force_output, 0.0)
	_radius = maxf(props.effect_radius, 0.1)

func apply(_delta: float, _state: Dictionary) -> void:
	_depth = 0.0
	_force_n = 0.0
	_active = false

	if chassis == null or not chassis.is_inside_tree() or _max_force <= 0.0:
		return

	_depth = _estimate_submersion()
	if _depth <= 0.0:
		return

	_active = true
	var frac: float = clampf(_depth / _radius, 0.0, 1.0)
	var force: float = _max_force * frac

	# Amortiguación vertical dentro del fluido (evita que rebote en la lámina).
	var v_desc: float = -point_velocity().y
	if v_desc > 0.0:
		force += minf(VERTICAL_DRAG * v_desc, _max_force)

	if force <= 0.0:
		return
	apply_force_at_mount(Vector3.UP * force)
	_force_n = force

func get_telemetry() -> Dictionary:
	return {
		"hover_dist": _depth,
		"force_n": _force_n,
		"active": _active,
	}

# ─── Internos ──────────────────────────────────────────────────────────────

## Profundidad estimada del bloque bajo la superficie del agua, en metros.
## 0.0 si no hay agua en rango.
##
## Orden de resolución:
##   1. `WaterVolume` (autoridad única, F1). Consulta O(1), determinista.
##   2. Compatibilidad: agua "legacy" marcada por meta/grupo (sin volumen).
## Sin ninguna de las dos, 0.0 → el provider queda inerte (regresión intacta).
func _estimate_submersion() -> float:
	var vol = WaterVolumeScript.find_for(chassis)
	if vol != null:
		var world_pos: Vector3 = chassis.global_transform * local_pos
		var q = vol.query_at(world_pos)
		# OJO: dentro de la huella, un punto SOBRE la superficie sigue siendo
		# `valid = true` con `depth` NEGATIVO. Usar `valid` aquí aplicaría
		# flotación a un vehículo en el aire. La prueba correcta es underwater.
		if not q.is_underwater:
			return 0.0
		return clampf(q.depth, 0.0, _radius)
	return _legacy_estimate_submersion()

## Estimación por sondas geométricas contra colisiones marcadas como agua.
## Se conserva como fallback para mapas/escenas que aún no declaran un
## `WaterVolume` (contrato de compatibilidad: comportamiento de hoy intacto).
func _legacy_estimate_submersion() -> float:
	# Sonda 1: bloque sobre la lámina (raycast descendente, toca áreas).
	var hit_down := _probe(Vector3.DOWN, _radius)
	if not hit_down.is_empty() and _is_water(hit_down.get("collider")):
		var d: float = _hit_distance(hit_down)
		return clampf(_radius - d, 0.0, _radius)

	# Sonda 2: bloque ya sumergido (superficie por encima del bloque).
	var hit_up := _probe(Vector3.UP, maxf(_radius * 4.0, 2.0))
	if not hit_up.is_empty() and _is_water(hit_up.get("collider")):
		return clampf(_hit_distance(hit_up), 0.0, _radius)

	# Sonda 3: el punto de montaje está DENTRO de un volumen de agua, así que
	# un raycast que nace en el interior no encuentra la lámina. Se asume
	# inmersión plena (la profundidad real no es observable sin el volumen).
	if _mount_inside_water():
		return _radius

	return 0.0

## ¿El punto de montaje cae dentro de algún colisionador de agua?
func _mount_inside_water() -> bool:
	var space: PhysicsDirectSpaceState3D = chassis.get_world_3d().direct_space_state
	if space == null:
		return false
	var from: Vector3 = chassis.global_transform * local_pos
	var params := PhysicsPointQueryParameters3D.new()
	params.position = from
	params.exclude = collision_exceptions
	params.collide_with_areas = true
	params.collide_with_bodies = true
	var hits: Array[Dictionary] = space.intersect_point(params, 8)
	for h in hits:
		if _is_water(h.get("collider")):
			return true
	return false

## Raycast desde el montaje. Incluye áreas para aceptar láminas de agua
## implementadas como Area3D. Excluye el propio vehículo.
func _probe(world_dir: Vector3, max_dist: float) -> Dictionary:
	if chassis == null or not chassis.is_inside_tree():
		return {}
	var dir := world_dir.normalized()
	if max_dist <= 0.0:
		return {}
	var space: PhysicsDirectSpaceState3D = chassis.get_world_3d().direct_space_state
	if space == null:
		return {}
	var from: Vector3 = chassis.global_transform * local_pos
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * max_dist)
	query.exclude = collision_exceptions
	query.collide_with_areas = true
	query.collide_with_bodies = true
	return space.intersect_ray(query)

func _hit_distance(hit: Dictionary) -> float:
	var from: Vector3 = chassis.global_transform * local_pos
	var pos: Vector3 = hit.get("position", from)
	return from.distance_to(pos)

## ¿Este colisionador representa agua?
static func _is_water(collider: Object) -> bool:
	if collider == null or not (collider is Node):
		return false
	var node := collider as Node
	if node.has_meta("is_water") and bool(node.get_meta("is_water")):
		return true
	if node.has_meta("surface_type"):
		var st := str(node.get_meta("surface_type")).to_lower()
		if st in WATER_TYPES:
			return true
	if node.is_in_group("water"):
		return true
	return false
