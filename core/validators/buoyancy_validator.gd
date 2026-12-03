## buoyancy_validator.gd
## Validador especializado en Hidrodinámica y Flotabilidad (Principio de Arquímedes).
## Implementa la Sección 3 de docs/screwdriver-mvp-diseno.md.
##
## Determina:
##   - Volumen desplazado total V y masa de agua desalojada
##   - Flotabilidad positiva (flota) vs negativa (se hunde)
##   - Línea de flotación estática en equilibrio
##   - Centro de flotabilidad (CB) frente a Centro de masa (CM)

class_name BuoyancyValidator
extends "res://core/validators/base_validator.gd"

const FluidStats = preload("res://core/fluid_stats.gd")
const PartData = preload("res://core/part_data.gd")

var fluid_stats = FluidStats.new()

## Ejecuta el cálculo hidrostático sobre el vehículo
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

	var current_hash := compute_graph_hash(graph)
	if current_hash == last_graph_hash and status == ValidationStatus.OK:
		return status

	var micro_size: float = PartData.MICRO_CELL_SIZE
	var voxel_volume: float = micro_size * micro_size * micro_size

	var total_voxels: int = 0
	var weighted_pos: Vector3 = Vector3.ZERO
	var total_mass: float = 0.0
	var min_y_voxel: int = 99999
	var max_y_voxel: int = -99999

	for raw in configs:
		var c := raw as PartConfig
		var m: float = PartData.get_mass(c.part_type)
		total_mass += m

		var voxels := c.get_occupied_voxels()
		for v in voxels:
			total_voxels += 1
			weighted_pos += Vector3(float(v.x), float(v.y), float(v.z)) * micro_size
			min_y_voxel = mini(min_y_voxel, v.y)
			max_y_voxel = maxi(max_y_voxel, v.y)

	var displaced_vol: float = float(total_voxels) * voxel_volume
	var max_water_mass: float = displaced_vol * FluidStats.WATER_DENSITY # kg de agua máxima

	fluid_stats.displaced_volume = displaced_vol
	fluid_stats.total_mass = total_mass
	fluid_stats.water_drag_coefficient = 1.35

	if total_voxels > 0:
		fluid_stats.buoyancy_center = weighted_pos / float(total_voxels)
	else:
		fluid_stats.buoyancy_center = Vector3.ZERO

	# Comprobación de flotación: ¿El empuje máximo desalojado supera el peso del vehículo?
	if max_water_mass > total_mass and total_mass > 0.0:
		fluid_stats.is_floating = true
		var submerged_fraction: float = total_mass / max_water_mass
		# Calcular cota de la línea de flotación
		var total_height_m: float = float(max_y_voxel - min_y_voxel + 1) * micro_size
		var waterline_offset: float = float(min_y_voxel) * micro_size + (total_height_m * submerged_fraction)
		fluid_stats.waterline_y = waterline_offset

		status = ValidationStatus.OK
		message = "Vehículo Flotante: %.1f kg < %.1f kg desalojados (Inmersión: %.0f%%)" % [
			total_mass, max_water_mass, submerged_fraction * 100.0
		]
	else:
		fluid_stats.is_floating = false
		fluid_stats.waterline_y = float(max_y_voxel + 1) * micro_size
		status = ValidationStatus.WARNING
		message = "Vehículo Pesado: %.1f kg > %.1f kg desalojados (Se hunde)" % [
			total_mass, max_water_mass
		]

	last_graph_hash = current_hash
	last_validation_time_msec = Time.get_ticks_msec()
	return status

func _reset_stats() -> void:
	fluid_stats = FluidStats.new()
