## powertrain_solver.gd
## Resolver cinemático y dinámico del tren motriz para RSD.
##
## Reglas auténticas de Screw Drivers (ILSpy / CarAnalyzer / PowertrainAnalyzer):
##   • La potencia viaja ÚNICAMENTE a través de componentes del tren motriz:
##     Motor -> Eje/Engranaje -> Eje/Engranaje -> Rueda.
##   • Los engranajes transmiten par por acoplamiento discreto (GearsAnalyzer.can_mesh)
##     o compartiendo eje coaxial (1:1).
##   • Las ruedas ÚNICAMENTE reciben par si su buje central conecta físicamente
##     con un eje, engranaje o motor conectado a la transmisión.
##   • Ruedas no conectadas son ruedas libres (MechanicalOutputEmptyWheel, 0 par).
##   • Si 0 ruedas están conectadas: el vehículo NO avanza (sin tracción).

class_name PowertrainSolver
extends RefCounted

const GearsAnalyzer = preload("res://core/gears_analyzer.gd")
const PartPortSpec = preload("res://core/part_port_spec.gd")
const ModularEngineSolver = preload("res://core/modular_engine_solver.gd")
const ChainLinkSolver = preload("res://core/chain_link_solver.gd")

## Resultado del análisis del tren motriz
class PowertrainResult:
	var has_engine: bool = false
	var has_gearbox: bool = false
	var total_ratio: float = 1.0           ## Ratio motor -> ruedas (ej: 3.0 para reducción 3:1)
	var total_torque: float = 0.0          ## Nm totales entregados a las ruedas motrices
	var max_wheel_speed: float = 35.0      ## rad/s máximo en ruedas motrices
	var meshed_gear_count: int = 0         ## Cantidad de engranajes acoplados
	var powered_wheel_indices: Array[int] = [] ## Índices de ruedas que reciben tracción directa
	var gear_speeds: Dictionary = {}       ## PartConfig -> float (velocidad angular relativa para visuales)
	var powertrain_summary: String = ""    ## Texto legible para HUD (ej: 'Reducción 3:1')
	var gear_torques: Dictionary = {}          ## PartConfig -> float (Nm transferidos por cada engranaje)
	var overstressed_gears: Array[PartConfig] = [] ## Engranajes que superan su límite de par de ruptura
	var is_overstressed: bool = false          ## true si algún engranaje sufre fatiga/rotura por sobrecarga
	var dominant_motor_family: int = 0         ## PartPortSpec.MotorFamily dominante del tren motriz
	var modular_assemblies: Array = []         ## Array[ModularEngineSolver.EngineAssembly] activos
	var modular_inertia_rate: float = 0.0      ## >0 si hay motor modular activo
	var chain_links: Array = []                ## Array[ChainLinkSolver.ChainLink] resueltos

## Resuelve el tren motriz de una lista de piezas del vehículo.
static func solve(all_configs: Array[PartConfig], wheel_configs: Array[PartConfig], explicit_chain_links: Array = []) -> PowertrainResult:
	var result := PowertrainResult.new()
	result.chain_links = ChainLinkSolver.resolve_links(all_configs, explicit_chain_links)

	var motors: Array[PartConfig] = []
	var gears: Array[PartConfig] = []
	var axles: Array[PartConfig] = []

	var base_motor_torque: float = 0.0
	var max_single_torque: float = -1.0

	for c in all_configs:
		var pt := c.part_type
		if PartData.is_motor(pt):
			motors.append(c)
			var t_out: float = PartData.get_props(pt).torque_output
			base_motor_torque += t_out
			if t_out > max_single_torque:
				max_single_torque = t_out
				result.dominant_motor_family = PartPortSpec.get_motor_family(pt)
		elif PartData.is_gear(pt):
			gears.append(c)
		elif PartData.is_axle(pt) or PartData.is_suspension(pt):
			axles.append(c)

	var mod_assemblies := ModularEngineSolver.solve_assemblies(all_configs)
	var crank_sources: Array[PartConfig] = []
	for asm in mod_assemblies:
		if asm.torque_output > 0.0:
			base_motor_torque += asm.torque_output
			result.modular_assemblies.append(asm)
			result.modular_inertia_rate = asm.inertia_rate
			if asm.torque_output > max_single_torque:
				max_single_torque = asm.torque_output
				result.dominant_motor_family = PartPortSpec.MotorFamily.V_ENGINE if asm.layout == ModularEngineSolver.EngineLayout.V_ANGLE else PartPortSpec.MotorFamily.COMBUSTION
			for cr in asm.crankcases:
				crank_sources.append(cr)
				result.gear_speeds[cr] = 1.0

	result.has_engine = (not motors.is_empty()) or (not result.modular_assemblies.is_empty())

	if not result.has_engine:
		result.total_ratio = 1.0
		result.total_torque = 0.0
		result.max_wheel_speed = 0.0
		result.powertrain_summary = mod_assemblies[0].summary if not mod_assemblies.is_empty() else "⚠️ Sin motor"
		return result

	# Propagación de rotación y relaciones de engranajes (BFS desde ejes de salida de motores)
	# states: PartConfig -> { "speed": float, "ratio": float }
	var states: Dictionary = {}
	var queue: Array[PartConfig] = []

	# 1. Semillas: Piezas acopladas mecánicamente al eje de salida de cada motor o cárter modular
	var all_sources: Array[PartConfig] = []
	all_sources.append_array(motors)
	all_sources.append_array(crank_sources)
	for m in all_sources:
		for g in gears:
			if _is_motor_connected(m, g):
				states[g] = { "speed": 1.0, "ratio": 1.0 }
				queue.append(g)
		for a in axles:
			if _is_motor_connected(m, a):
				states[a] = { "speed": 1.0, "ratio": 1.0 }
				queue.append(a)

	# 2. Propagación BFS por engranado y ejes continuos
	var visited: Dictionary = {}
	while not queue.is_empty():
		var curr: PartConfig = queue.pop_front()
		if visited.has(curr):
			continue
		visited[curr] = true

		var curr_st: Dictionary = states[curr]
		var curr_speed: float = curr_st["speed"]
		var curr_ratio: float = curr_st["ratio"]

		if PartData.is_gear(curr.part_type):
			var teeth_curr := PartData.get_gear_teeth(curr.part_type)

			# A) Engranajes acoplados por dientes (GearsAnalyzer.can_mesh)
			for other_g in gears:
				if visited.has(other_g):
					continue
				if GearsAnalyzer.can_mesh(curr, other_g):
					var teeth_other := PartData.get_gear_teeth(other_g.part_type)
					var step_ratio := float(teeth_other) / float(teeth_curr)
					var next_speed := -curr_speed * (float(teeth_curr) / float(teeth_other))
					var next_ratio := curr_ratio * step_ratio

					if not states.has(other_g):
						states[other_g] = { "speed": next_speed, "ratio": next_ratio }
						queue.append(other_g)
						result.meshed_gear_count += 1

			# B) Ejes concéntricos (eje que atraviesa el centro del engranaje)
			for a in axles:
				if visited.has(a):
					continue
				if _is_same_shaft(curr, a):
					states[a] = { "speed": curr_speed, "ratio": curr_ratio }
					queue.append(a)

			# C) Piñones enlazados por cadena (mismo sentido de giro +)
			for link in result.chain_links:
				var partner: PartConfig = null
				var step_ratio: float = link.ratio
				if link.sprocket_a == curr:
					partner = link.sprocket_b
				elif link.sprocket_b == curr:
					partner = link.sprocket_a
					step_ratio = 1.0 / maxf(0.01, link.ratio)
				if partner != null and not visited.has(partner) and not states.has(partner):
					states[partner] = { "speed": curr_speed / step_ratio, "ratio": curr_ratio * step_ratio }
					queue.append(partner)
					result.meshed_gear_count += 1

		elif PartData.is_axle(curr.part_type) or PartData.is_suspension(curr.part_type):
			# Eje o cardán de suspensión transmite rotación 1:1 a engranajes o ejes en su misma línea
			if PartData.is_suspension(curr.part_type):
				result.gear_speeds[curr] = curr_speed
			for g in gears:
				if visited.has(g):
					continue
				if _is_same_shaft(curr, g):
					states[g] = { "speed": curr_speed, "ratio": curr_ratio }
					queue.append(g)

			for other_a in axles:
				if visited.has(other_a):
					continue
				if _is_same_shaft(curr, other_a):
					states[other_a] = { "speed": curr_speed, "ratio": curr_ratio }
					queue.append(other_a)

	# 3. Guardar velocidades angulares para animación visual en Drive Mode
	for part in states:
		result.gear_speeds[part] = states[part]["speed"]

	# 4. Vincular con ruedas: ÚNICAMENTE ruedas que conecten mecánicamente a un eje, engranaje o motor energizado
	var connected_ratios: Array[float] = []
	for i in wheel_configs.size():
		var w := wheel_configs[i]
		var wheel_ratio: float = -1.0

		# A) Conexión a través de engranajes o ejes energizados en el buje
		for part in states:
			if _is_wheel_connected_to_driving_part(w, part as PartConfig):
				wheel_ratio = states[part]["ratio"]
				break

		# B) Conexión directa motor -> rueda (motor pegado al buje de la rueda)
		if wheel_ratio < 0.0:
			for m in motors:
				if _is_wheel_connected_to_driving_part(w, m):
					wheel_ratio = 1.0
					break

		if wheel_ratio > 0.0:
			result.powered_wheel_indices.append(i)
			connected_ratios.append(wheel_ratio)

	# 5. Evaluación de tracción real (Screw Drivers: Sin conexión = Sin tracción)
	if result.powered_wheel_indices.is_empty():
		result.has_gearbox = false
		result.total_ratio = 1.0
		result.total_torque = 0.0 # Cero par a las ruedas
		result.max_wheel_speed = 0.0
		result.powertrain_summary = "⚠️ Ruedas desconectadas (sin tracción)"
	else:
		result.has_gearbox = (result.meshed_gear_count > 0)
		var avg_ratio: float = 0.0
		for r in connected_ratios:
			avg_ratio += r
		avg_ratio /= float(connected_ratios.size())

		result.total_ratio = avg_ratio
		result.total_torque = base_motor_torque * avg_ratio
		result.max_wheel_speed = clampf(35.0 / avg_ratio, 8.0, 95.0)

		var drive_type: String = ""
		if result.powered_wheel_indices.size() == wheel_configs.size() and wheel_configs.size() >= 4:
			drive_type = "AWD"
		elif result.powered_wheel_indices.size() == 2:
			drive_type = "2WD"
		else:
			drive_type = "%d Ruedas" % result.powered_wheel_indices.size()

		if is_equal_approx(avg_ratio, 1.0):
			result.powertrain_summary = "⚙️ %s Directa 1.0:1" % drive_type
		elif avg_ratio > 1.05:
			result.powertrain_summary = "⚙️ %s Reducción %.1f:1 (Torque ×%.1f) 🚀" % [drive_type, avg_ratio, avg_ratio]
		else:
			result.powertrain_summary = "⚙️ %s Overdrive %.2f:1 (Velocidad ×%.1f) ⚡" % [drive_type, avg_ratio, 1.0 / avg_ratio]

	# 6. Evaluación de Tensión Mecánica y Fatiga (Etapa 2)
	# Si existen múltiples engranajes en paralelo sobre un mismo eje, el par se reparte equitativamente (T / N)
	_calculate_gear_stress(gears, states, base_motor_torque, result)

	return result

## Calcula el reparto de par y la tensión mecánica en cada engranaje acoplado.
## Reparte el torque equitativamente entre N engranajes coplanares en paralelo (T_engranaje = T_eje / N).
static func _calculate_gear_stress(gears: Array[PartConfig], states: Dictionary, base_motor_torque: float, result: PowertrainResult) -> void:
	for g in gears:
		if not states.has(g):
			continue
		var g_ratio: float = states[g]["ratio"]
		var shaft_torque: float = base_motor_torque * g_ratio

		# Buscar todos los engranajes con los que engrana directamente
		var meshed_partners: Array[PartConfig] = []
		for other in gears:
			if other != g and GearsAnalyzer.can_mesh(g, other):
				meshed_partners.append(other)

		if meshed_partners.is_empty():
			result.gear_torques[g] = 0.0
			continue

		# Para cada pareja de engranado, calcular cuántos contactos en paralelo comparten sus respectivos ejes
		var min_parallel_count: int = 999
		for partner in meshed_partners:
			var parallel_pairs: int = 0
			for ga in gears:
				if ga == g or _is_same_shaft(g, ga):
					for gb in gears:
						if gb == partner or _is_same_shaft(partner, gb):
							if GearsAnalyzer.can_mesh(ga, gb):
								parallel_pairs += 1
			if parallel_pairs > 0 and parallel_pairs < min_parallel_count:
				min_parallel_count = parallel_pairs

		var n_parallel: int = maxi(1, min_parallel_count if min_parallel_count < 999 else 1)
		var t_gear: float = shaft_torque / float(n_parallel)
		result.gear_torques[g] = t_gear

		var t_limit: float = PartData.get_gear_max_torque(g.part_type)
		if t_limit > 0.0 and t_gear > t_limit:
			if not result.overstressed_gears.has(g):
				result.overstressed_gears.append(g)
			result.is_overstressed = true

	# Ordenar engranajes sobrecargados de mayor a menor severidad (ratio T / T_limit)
	# Garantiza matemáticamente que el eslabón más débil (ej: piñón 8T de 50 Nm frente a corona de 280 Nm) sea el primero en romper
	if result.is_overstressed:
		result.overstressed_gears.sort_custom(func(a: PartConfig, b: PartConfig) -> bool:
			var la: float = PartData.get_gear_max_torque(a.part_type)
			var lb: float = PartData.get_gear_max_torque(b.part_type)
			var ta: float = result.gear_torques.get(a, 0.0)
			var tb: float = result.gear_torques.get(b, 0.0)
			var sa: float = (ta / la) if la > 0.0 else 0.0
			var sb: float = (tb / lb) if lb > 0.0 else 0.0
			return sa > sb
		)
		result.powertrain_summary += " | ⚠️ Fatiga de engranajes (sobrecarga)"

## Determina la celda del buje interior de la rueda donde conecta el eje.
static func _get_wheel_hub_inner_cell(wheel: PartConfig) -> Vector3i:
	match wheel.direction:
		1: # EAST (+X) -> rueda derecha, buje interior hacia -X
			return wheel.position - Vector3i(PartData.SUBDIVISIONS, 0, 0)
		3: # WEST (-X) -> rueda izquierda, buje interior hacia +X
			return wheel.position + Vector3i(PartData.SUBDIVISIONS, 0, 0)
		0: # NORTH (+Z) -> hacia -Z
			return wheel.position - Vector3i(0, 0, PartData.SUBDIVISIONS)
		2: # SOUTH (-Z) -> hacia +Z
			return wheel.position + Vector3i(0, 0, PartData.SUBDIVISIONS)
		4: # UP (+Y) -> hacia -Y
			return wheel.position - Vector3i(0, PartData.SUBDIVISIONS, 0)
		5: # DOWN (-Y) -> hacia +Y
			return wheel.position + Vector3i(0, PartData.SUBDIVISIONS, 0)
		_:
			return wheel.position

## Verifica si una rueda está acoplada mecánicamente a una pieza motriz (eje, engranaje o motor).
static func _is_wheel_connected_to_driving_part(wheel: PartConfig, part: PartConfig) -> bool:
	if wheel == null or part == null:
		return false

	var w_axis := GearsAnalyzer._direction_to_vec(wheel.direction)
	var diff := Vector3(part.position - wheel.position)

	# 1. Caso Eje de transmisión o Cardán de Suspensión:
	# El eje/cardán DEBE ser colineal con el eje de rotación de la rueda y alojarse en su buje central
	if PartData.is_axle(part.part_type) or PartData.is_suspension(part.part_type):
		if not GearsAnalyzer._same_axis(wheel.direction, part.direction):
			return false
		if GearsAnalyzer._perp_distance(diff, w_axis) != 0:
			return false
		var axle_len: int = maxi(3 if PartData.is_suspension(part.part_type) else 1, part.length_in_voxels)
		var half_len: int = axle_len / 2
		var dist_along: float = absf(diff.dot(w_axis))
		return dist_along <= float(half_len + PartData.SUBDIVISIONS)

	# 2. Caso Motor directo acoplado al buje:
	if PartData.is_motor(part.part_type):
		if not GearsAnalyzer._same_axis(wheel.direction, part.direction):
			return false
		if GearsAnalyzer._perp_distance(diff, w_axis) != 0:
			return false
		var dist_along: float = absf(diff.dot(w_axis))
		return dist_along <= float(PartData.SUBDIVISIONS)

	# 3. Caso Engranaje directo concéntrico en la misma celda/buje:
	if PartData.is_gear(part.part_type):
		if not GearsAnalyzer._same_axis(wheel.direction, part.direction):
			return false
		return wheel.position == part.position

	return false

## Verifica si un eje o engranaje está acoplado mecánicamente al eje de salida de un motor.
static func _is_motor_connected(motor: PartConfig, target: PartConfig) -> bool:
	if not GearsAnalyzer._same_axis(motor.direction, target.direction):
		return false
	var m_axis_vec := GearsAnalyzer._direction_to_vec(motor.direction)
	var delta := Vector3(target.position - motor.position)
	var perp_dist: int = GearsAnalyzer._perp_distance(delta, m_axis_vec)
	if perp_dist != 0:
		return false
	var along: float = delta.dot(m_axis_vec)
	# El eje de salida del motor conecta hacia adelante (+3.5), y por túnel pasante a suspensiones en ambos lados (±3.5)
	if PartData.is_suspension(target.part_type):
		return absf(along) <= 3.5
	return along >= -0.5 and along <= 3.5

## Verifica si dos piezas comparten el mismo eje de rotación y son contiguas o concéntricas a lo largo del mismo.
static func _is_same_shaft(p1: PartConfig, p2: PartConfig) -> bool:
	if not GearsAnalyzer._same_axis(p1.direction, p2.direction):
		return false
	var axis_vec: Vector3 = GearsAnalyzer._direction_to_vec(p1.direction)
	var delta := Vector3(p2.position - p1.position)
	var perp_dist: int = GearsAnalyzer._perp_distance(delta, axis_vec)
	if perp_dist != 0:
		return false # no están en la misma línea
	var along_axis: float = absf(delta.dot(axis_vec))
	var r1: int = (p1.length_in_voxels / 2) if PartData.is_axle(p1.part_type) else 1
	var r2: int = (p2.length_in_voxels / 2) if PartData.is_axle(p2.part_type) else 1
	var max_reach: float = float(r1 + r2 + 1)
	return along_axis <= max_reach
