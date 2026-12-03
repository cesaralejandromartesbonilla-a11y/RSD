## vehicle_validator.gd
## Validador previo a la liberación del vehículo (Pre-Drive Stage / Checklist).
## Basado en la arquitectura de Screw Drivers (BuildChecklistPanel / LoosePartsAnalyzer / CarCheckRules).
class_name VehicleValidator
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")

class ValidationReport:
	var is_valid: bool = true
	var loose_parts: Array[PartConfig] = []
	var unmounted_gears: Array[PartConfig] = []
	var unmounted_wheels: Array[PartConfig] = []
	var has_motor: bool = false
	var has_wheels: bool = false
	var warnings: Array[String] = []

	func has_blocking_issues() -> bool:
		return not loose_parts.is_empty() or not unmounted_gears.is_empty() or not unmounted_wheels.is_empty()

	func get_summary() -> String:
		var msgs: Array[String] = []
		if not loose_parts.is_empty():
			msgs.append("• %d pieza(s) suelta(s) o desconectadas del chasis" % loose_parts.size())
		if not unmounted_gears.is_empty():
			msgs.append("• %d engranaje(s) flotante(s) sin eje de transmisión" % unmounted_gears.size())
		if not unmounted_wheels.is_empty():
			msgs.append("• %d rueda(s) flotante(s) sin eje de montaje" % unmounted_wheels.size())
		if not has_motor:
			msgs.append("• No hay motor instalado (0 kW)")
		if not has_wheels:
			msgs.append("• No hay ruedas para rodar")
		return "\n".join(msgs)

## Realiza un análisis exhaustivo del vehículo en el grafo antes de liberarlo.
static func validate(graph: Node) -> ValidationReport:
	var report := ValidationReport.new()
	if graph == null:
		report.is_valid = false
		return report

	var all_configs: Array = graph.get_all_configs()
	if all_configs.is_empty():
		report.is_valid = false
		report.warnings.append("El vehículo no contiene piezas.")
		return report

	# 1. Detección de piezas sueltas / islas desconectadas (LooseParts)
	var components: Array = graph.get_connected_components()
	if components.size() > 1:
		for i in range(1, components.size()):
			var sec: Array = components[i]
			for raw in sec:
				report.loose_parts.append(raw as PartConfig)

	# 2. Detección de motores, ruedas y engranajes montados
	for raw in all_configs:
		var cfg := raw as PartConfig
		if PartData.is_motor(cfg.part_type):
			report.has_motor = true
		elif PartData.is_wheel(cfg.part_type):
			report.has_wheels = true
			# Seguro de ruedas: una rueda DEBE estar montada sobre un eje (o eje de motor),
			# nunca flotando en el aire ni pegada directamente a la pared de un bloque de chasis
			var has_adjacent_axle := false
			var offsets: Array[Vector3i] = [
				Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
				Vector3i(0, 1, 0), Vector3i(0, -1, 0),
				Vector3i(0, 0, 1), Vector3i(0, 0, -1),
				Vector3i(0, 0, 0)
			]
			var fwd: Vector3i = PartConfig.get_direction_vector(cfg.direction)
			for d in range(1, 3):
				if not offsets.has(fwd * d): offsets.append(fwd * d)
				if not offsets.has(-fwd * d): offsets.append(-fwd * d)
				if not offsets.has(Vector3i(d, 0, 0)): offsets.append(Vector3i(d, 0, 0))
				if not offsets.has(Vector3i(-d, 0, 0)): offsets.append(Vector3i(-d, 0, 0))

			for off in offsets:
				var adj_part: PartConfig = graph.get_part_at_voxel(cfg.position + off)
				if adj_part != null and adj_part != cfg:
					if PartData.is_axle(adj_part.part_type) or PartData.is_motor(adj_part.part_type):
						has_adjacent_axle = true
						break
			if not has_adjacent_axle:
				report.unmounted_wheels.append(cfg)

		elif PartData.is_gear(cfg.part_type):
			# Un engranaje debe estar montado sobre un eje que pase por su orificio central
			# (o alimentado directamente por un eje o motor coaxial)
			var center_part: PartConfig = graph.get_part_at_voxel(cfg.position)
			var is_mounted: bool = false
			if center_part != null and PartData.is_axle(center_part.part_type):
				is_mounted = true
			else:
				# Verificar si algún eje colineal pasa adyacente en su túnel
				var fwd: Vector3i = PartConfig.get_direction_vector(cfg.direction)
				var p_front: PartConfig = graph.get_part_at_voxel(cfg.position + fwd)
				var p_back: PartConfig = graph.get_part_at_voxel(cfg.position - fwd)
				if (p_front != null and PartData.is_axle(p_front.part_type)) or (p_back != null and PartData.is_axle(p_back.part_type)):
					is_mounted = true
				else:
					# Verificar si está acoplado al eje de salida de un motor
					for raw_m in all_configs:
						var mc := raw_m as PartConfig
						if PartData.is_motor(mc.part_type) and PowertrainSolver._is_motor_connected(mc, cfg):
							is_mounted = true
							break

			if not is_mounted:
				report.unmounted_gears.append(cfg)

	report.is_valid = report.has_motor and report.has_wheels and not report.has_blocking_issues()
	return report
