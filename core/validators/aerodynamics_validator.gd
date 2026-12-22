## aerodynamics_validator.gd
## Validador especializado en Aerodinámica y Túnel de Viento Virtual.
## Implementa el Pipeline de Precálculo (Sección 4 y 5 de docs/screwdriver-mvp-diseno.md).
##
## Características:
##   - Proyección de rayos frontales sobre la silueta del vehículo
##   - Cálculo de área frontal efectiva A, coeficiente de arrastre Cd y carga vertical Cl (Downforce)
##   - Detección de orificios pasantes (Technic holes) que dejan pasar el flujo
##   - Recálculo parcial desde el Punto de Cambio (descarta cambios internos sin impacto frontal)
##   - Generación de estelas 3D (StreamLines) para visualización en el taller

class_name AerodynamicsValidator
extends "res://core/validators/base_validator.gd"

const FluidStats = preload("res://core/fluid_stats.gd")
const PartData = preload("res://core/part_data.gd")
const PartEnums = preload("res://core/part_enums.gd")

var fluid_stats = FluidStats.new()

## Estructura de líneas de corriente para visualización 3D en el taller
## Cada elemento es un Dictionary con:
##   "points": Array[Vector3], "cd": float, "is_hit": bool, "downforce": float, "part_hash": int
var streamlines: Array[Dictionary] = []

## Memoria del validador: Mapa de hash de pieza -> Array de rayos que impactan esa pieza
var impact_map: Dictionary = {}

## Límites espaciales en micro-voxeles
var min_voxel: Vector3i = Vector3i.ZERO
var max_voxel: Vector3i = Vector3i.ZERO

const DEFAULT_FLAT_CD: float = 1.05       ## Cara perpendicular plana (tipo bloque/ladrillo)
const SLOPED_CD: float = 0.35             ## Superficie inclinada o aerodinámica
const AXLE_CD: float = 0.45               ## Superficie cilíndrica de eje
const WHEEL_CD: float = 0.60              ## Superficie de rueda
const SPOILER_DOWNFORCE_CL: float = 1.20   ## Coeficiente de carga vertical en alerones

## Ejecuta el túnel de viento virtual completo sobre el vehículo
func validate(graph: Object) -> ValidationStatus:
	if graph == null:
		status = ValidationStatus.ERROR
		message = "Grafo de vehículo nulo"
		return status

	var configs: Array = graph.get_all_configs()
	if configs.is_empty():
		status = ValidationStatus.WARNING
		message = "Vehículo vacío (sin piezas)"
		_reset_stats()
		return status

	# 1. Verificar si el grafo no cambió en absoluto (Memoria del Validador)
	var current_hash := compute_graph_hash(graph)
	if current_hash == last_graph_hash and status == ValidationStatus.OK:
		return status

	# 2. Calcular límites envolventes en micro-voxeles
	_compute_voxel_bounds(graph)

	# 3. Lanzar túnel de raycasts de frente hacia atrás
	_cast_wind_tunnel_rays(graph)

	last_graph_hash = current_hash
	last_validation_time_msec = Time.get_ticks_msec()
	status = ValidationStatus.OK
	message = "Aerodinámica precalculada: Cd=%.2f, A=%.2f m², Cl=%.2f" % [
		fluid_stats.drag_coefficient,
		fluid_stats.frontal_area,
		fluid_stats.downforce_coefficient
	]
	return status

## Verifica si los cambios afectan a las piezas con impacto aerodinámico (Punto de Cambio)
func is_affected_by_change(modified_configs: Array) -> bool:
	if impact_map.is_empty():
		return true
	for raw in modified_configs:
		var cfg := raw as PartConfig
		if cfg != null and impact_map.has(cfg.compute_hash()):
			return true
	return false

## Recálculo parcial incremental si una pieza frontal se modifica o desprende
func recalculate_from_change_point(graph: Object, modified_configs: Array) -> ValidationStatus:
	if not is_affected_by_change(modified_configs):
		# El cambio ocurrió en una pieza interna sin exposición frontal -> 0 coste
		return status
	return validate(graph)

func _reset_stats() -> void:
	fluid_stats = FluidStats.new()
	streamlines.clear()
	impact_map.clear()

func _compute_voxel_bounds(graph: Object) -> void:
	min_voxel = Vector3i(99999, 99999, 99999)
	max_voxel = Vector3i(-99999, -99999, -99999)
	var configs: Array = graph.get_all_configs()
	for raw in configs:
		var c := raw as PartConfig
		for v in c.get_occupied_voxels():
			min_voxel.x = mini(min_voxel.x, v.x)
			min_voxel.y = mini(min_voxel.y, v.y)
			min_voxel.z = mini(min_voxel.z, v.z)
			max_voxel.x = maxi(max_voxel.x, v.x)
			max_voxel.y = maxi(max_voxel.y, v.y)
			max_voxel.z = maxi(max_voxel.z, v.z)

## Proyecta rayos a lo largo del eje Z (de frente -Z hacia atrás +Z) sobre el volumen ocupado
func _cast_wind_tunnel_rays(graph: Object) -> void:
	streamlines.clear()
	impact_map.clear()

	var total_hit_columns: int = 0
	var sum_cd: float = 0.0
	var sum_downforce: float = 0.0
	var weighted_pos_sum: Vector3 = Vector3.ZERO
	var micro_size: float = PartData.MICRO_CELL_SIZE

	var front_z: int = min_voxel.z
	var rear_z: int = max_voxel.z
	var margin_z: float = micro_size * 2.0

	for y in range(min_voxel.y, max_voxel.y + 1):
		for x in range(min_voxel.x, max_voxel.x + 1):
			var ray_start := Vector3(float(x) * micro_size, float(y) * micro_size, float(front_z) * micro_size - margin_z)
			var ray_end := Vector3(float(x) * micro_size, float(y) * micro_size, float(rear_z) * micro_size + margin_z)

			# 1. Recorrer en profundidad Z recolectando las partes encontradas a lo largo de este rayo
			var ray_hits: Array[Dictionary] = [] # Array de {"part": PartConfig, "z": int}
			var prev_part: PartConfig = null
			for z in range(front_z, rear_z + 1):
				var sample_v := Vector3i(x, y, z)
				var part: PartConfig = graph.get_part_at_voxel(sample_v)
				if part != null and part != prev_part:
					ray_hits.append({"part": part, "z": z})
					prev_part = part
					# Si la pieza es un bloque sólido cerrado, bloquea el rayo completamente
					var test_props := _evaluate_aero_properties(part, min_voxel.y)
					if test_props.get("is_solid", false):
						break

			if ray_hits.is_empty():
				# Flujo libre sin obstáculos
				streamlines.append({
					"points": [ray_start, ray_end],
					"cd": 0.0,
					"is_hit": false,
					"downforce": 0.0,
					"part_hash": 0,
					"is_turbulent": false
				})
				continue

			# 2. Seguir la forma completa del vehículo a lo largo del rayo
			total_hit_columns += 1
			var flow_dirty: bool = false
			var shielded: bool = false
			var stream_points: Array[Vector3] = [ray_start]
			var ray_max_downforce: float = 0.0
			var ray_total_cd: float = 0.0

			for hit_info in ray_hits:
				var part: PartConfig = hit_info.part
				var z_hit: int = hit_info.z
				var hit_point := Vector3(float(x) * micro_size, float(y) * micro_size, float(z_hit) * micro_size)
				var p_hash: int = part.compute_hash()

				var props := _evaluate_aero_properties(part, min_voxel.y)
				var part_cd: float = props.cd
				var part_down: float = props.cl

				# Blindaje frontal: si un carenado o suelo precede al componente
				if shielded and (props.role == "wheel" or props.role == "dirty_mech"):
					part_cd *= 0.50
					props.is_dirty = false

				if props.get("is_shield", false) or props.get("is_floor", false):
					shielded = true

				# Objetos aerodinámicamente sucios generan estela turbulenta
				if props.is_dirty:
					flow_dirty = true

				# Si una superficie aerodinámica se encuentra inmersa en aire sucio:
				if flow_dirty and (part_down > 0.0 or PartData.is_aero_surface(part.part_type)):
					# Penalización drástica: Downforce cae un 65% y arrastre inducido sube un 50%
					part_down *= 0.35
					part_cd *= 1.50

				ray_total_cd += part_cd
				ray_max_downforce = maxf(ray_max_downforce, part_down)
				weighted_pos_sum += hit_point * part_cd

				# Registrar impacto para memoria y punto de cambio
				if not impact_map.has(p_hash):
					impact_map[p_hash] = []
				impact_map[p_hash].append(Vector2i(x, y))

				stream_points.append(hit_point)

			sum_cd += ray_total_cd
			sum_downforce += ray_max_downforce

			# Proyección final de la estela tras salir de la carrocería
			var last_hit_pt: Vector3 = stream_points.back()
			if ray_max_downforce > 0.0:
				stream_points.append(last_hit_pt + Vector3(0.0, -micro_size * 1.5, micro_size * 2.0))
			elif flow_dirty:
				# Estela turbulenta con ondulación / desprendimiento
				stream_points.append(last_hit_pt + Vector3(micro_size * 0.4, micro_size * 0.6, micro_size * 2.0))
			else:
				# Flujo laminar desviado sobre la silueta
				stream_points.append(last_hit_pt + Vector3(0.0, micro_size * 0.5, micro_size * 2.0))

			streamlines.append({
				"points": stream_points,
				"cd": ray_total_cd,
				"is_hit": true,
				"downforce": ray_max_downforce,
				"part_hash": ray_hits[0].part.compute_hash(),
				"is_turbulent": flow_dirty
			})

	# 4. Consolidar estadísticas en FluidStats
	var voxel_area: float = micro_size * micro_size
	fluid_stats.frontal_area = float(total_hit_columns) * voxel_area

	if total_hit_columns > 0:
		fluid_stats.drag_coefficient = sum_cd / float(total_hit_columns)
		fluid_stats.downforce_coefficient = sum_downforce / float(total_hit_columns)
		fluid_stats.center_of_pressure = weighted_pos_sum / maxf(sum_cd, 0.001)
	else:
		fluid_stats.drag_coefficient = 0.30
		fluid_stats.downforce_coefficient = 0.0
		fluid_stats.center_of_pressure = Vector3.ZERO

## Evalúa propiedades aerodinámicas completas y rol funcional por orientación 3D.
func _evaluate_aero_properties(cfg: PartConfig, min_y: int) -> Dictionary:
	if cfg == null:
		return {"cd": DEFAULT_FLAT_CD, "cl": 0.0, "is_dirty": false, "role": "flat_block", "is_solid": true}
	var pt: int = cfg.part_type

	# 0. Superficies de control T3 (388..390).
	# AUTORIDAD ÚNICA (Arcade A4): el drag y el downforce del spoiler los aplica
	# su ForceProvider en runtime, en el punto de montaje. El validador sólo
	# aporta la silueta aerodinámica: Cd ~0 y Cl 0 para no duplicar fuerzas.
	# Ailerón (388) y deriva (389) sólo generan pares de control; se modelan
	# como placas delgadas con un Cd residual.
	if pt == PartEnums.PartType.PART_AILERON or pt == PartEnums.PartType.PART_WING_FIN:
		return {"cd": 0.05, "cl": 0.0, "is_dirty": false, "role": "control_surface", "is_solid": false}
	if pt == PartEnums.PartType.PART_SPOILER:
		return {"cd": 0.0, "cl": 0.0, "is_dirty": false, "role": "spoiler", "is_solid": false}

	# 1. Componentes mecánicos y chasis
	if not PartData.is_aero_surface(pt):
		if PartData.is_wheel(pt):
			return {"cd": WHEEL_CD, "cl": 0.0, "is_dirty": true, "role": "wheel", "is_solid": false}
		if PartData.is_gear(pt) or PartData.is_motor(pt):
			return {"cd": 0.80, "cl": 0.0, "is_dirty": true, "role": "dirty_mech", "is_solid": false}
		if PartData.is_axle(pt):
			return {"cd": AXLE_CD, "cl": 0.0, "is_dirty": false, "role": "axle", "is_solid": false}
		return {"cd": DEFAULT_FLAT_CD, "cl": 0.0, "is_dirty": false, "role": "flat_block", "is_solid": true}

	# 2. Vigas en ángulo a 45°
	if pt == PartEnums.PartType.PART_BEAM_45X2 or pt == PartEnums.PartType.PART_BEAM_45X3 or pt == PartEnums.PartType.PART_BEAM_45X4:
		return {"cd": SLOPED_CD, "cl": SPOILER_DOWNFORCE_CL, "is_dirty": false, "role": "spoiler_beam", "is_solid": false}

	# 3. Planchas aerodinámicas modulares (350, 351, 352):
	# Su función física emerge puramente de la orientación de su vector normal n (eje UP local)
	var basis: Array[Vector3i] = PartConfig.get_orientation_basis(cfg.direction, cfg.rotation)
	var n := Vector3(basis[1]) # Normal de la plancha

	# A. Deriva / Refuerzo lateral / Endplate (normal hacia +-X)
	if absf(n.x) > 0.70:
		return {"cd": 0.05, "cl": 0.0, "is_dirty": false, "role": "endplate", "is_solid": false}

	# B. Parachoques / Placa frontal perpendicular (normal apunta hacia el viento -Z)
	if n.z < -0.70:
		return {"cd": DEFAULT_FLAT_CD, "cl": 0.0, "is_dirty": false, "role": "bumper", "is_shield": true, "is_solid": true}

	# C. Cuña / Splitter frontal (normal hacia arriba y -Z)
	if n.y > 0.20 and n.z < -0.20:
		return {"cd": 0.25, "cl": 0.40, "is_dirty": false, "role": "splitter", "is_shield": true, "is_solid": false}

	# D. Difusor trasero (en el fondo y <= 1, z > 0 con inclinación o escape hacia la zaga)
	if cfg.position.y <= 1 and cfg.position.z > 0 and (n.z > 0.15 or cfg.direction == PartEnums.PartDirection.SOUTH):
		return {"cd": 0.10, "cl": 0.75, "is_dirty": false, "role": "diffuser", "is_solid": false}

	# E. Suelo plano / Undertray (horizontal en la base y <= 1)
	if absf(n.y) > 0.70 and cfg.position.y <= 1:
		return {"cd": 0.04, "cl": 0.15, "is_dirty": false, "role": "floor", "is_floor": true, "is_solid": false}

	# F. Alerón (Spoiler / Wing):
	# Plancha inclinada hacia arriba/atrás o plancha horizontal montada en altura (alerón trasero/superior y >= 2)
	if (n.y > 0.20 and absf(n.z) > 0.15) or (absf(n.y) > 0.70 and cfg.position.y >= 2 and cfg.position.z >= 0):
		return {"cd": 0.35, "cl": SPOILER_DOWNFORCE_CL, "is_dirty": false, "role": "spoiler", "is_solid": false}

	# Plancha horizontal superior delantera (canard delantero)
	if absf(n.y) > 0.70 and cfg.position.y >= 2 and cfg.position.z < 0:
		return {"cd": 0.20, "cl": 0.50, "is_dirty": false, "role": "canard", "is_shield": true, "is_solid": false}

	return {"cd": 0.15, "cl": 0.10, "is_dirty": false, "role": "aero_plate", "is_solid": false}
