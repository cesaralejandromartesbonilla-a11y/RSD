## modular_engine_solver.gd
## Ensamblador lógico para motores de combustión modulares (370..374).
## Agrupa bloques Cárter/Cigüeñal (370) conectados, empareja Cilindros (371) + Culatas (372),
## clasifica disposición (SINGLE, INLINE, BOXER, V_ANGLE) y calcula par + fases de encendido.

class_name ModularEngineSolver
extends RefCounted

const GearsAnalyzer = preload("res://core/gears_analyzer.gd")

enum EngineLayout {
	NONE    = 0,
	SINGLE  = 1,
	INLINE  = 2,
	BOXER   = 3,
	V_ANGLE = 4,
}

const TORQUE_PER_CYLINDER: float = 55.0
const CELL_STEP: int = 3 # Subdivisión en micro-voxeles (PartData.SUBDIVISIONS)

class CylinderUnit:
	var crankcase: PartConfig
	var cylinder: PartConfig
	var head: PartConfig
	var normal: Vector3i = Vector3i.UP
	var phase_offset_rad: float = 0.0

class EngineAssembly:
	var crankcases: Array[PartConfig] = []
	var cylinders: Array[CylinderUnit] = []
	var incomplete_cylinders: int = 0
	var has_flywheel: bool = false
	var has_muffler: bool = false
	var layout: int = EngineLayout.NONE
	var torque_output: float = 0.0
	var inertia_rate: float = 6.0
	var firing_phases: Array[float] = []
	var summary: String = ""

static func solve_assemblies(all_configs: Array[PartConfig]) -> Array[EngineAssembly]:
	var crankcases: Array[PartConfig] = []
	var cylinders_by_pos: Dictionary = {}
	var heads_by_pos: Dictionary = {}
	var exhausts_by_pos: Dictionary = {}
	var flywheels: Array[PartConfig] = []

	for c in all_configs:
		match c.part_type:
			370: crankcases.append(c)
			371: cylinders_by_pos[c.position] = c
			372: heads_by_pos[c.position] = c
			373: exhausts_by_pos[c.position] = c
			374: flywheels.append(c)

	if crankcases.is_empty():
		return []

	var assemblies: Array[EngineAssembly] = []
	var visited_crank: Dictionary = {}
	var dirs: Array[Vector3i] = [
		Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]

	for root_crank in crankcases:
		if visited_crank.has(root_crank):
			continue
		var asm := EngineAssembly.new()
		var queue: Array[PartConfig] = [root_crank]
		visited_crank[root_crank] = true

		while not queue.is_empty():
			var curr: PartConfig = queue.pop_front()
			asm.crankcases.append(curr)
			var curr_axis := GearsAnalyzer._direction_to_vec(curr.direction)

			for other in crankcases:
				if visited_crank.has(other):
					continue
				if not GearsAnalyzer._same_axis(curr.direction, other.direction):
					continue
				var delta := Vector3(other.position - curr.position)
				if GearsAnalyzer._perp_distance(delta, curr_axis) == 0 and absf(delta.dot(curr_axis)) <= float(CELL_STEP) + 0.5:
					visited_crank[other] = true
					queue.append(other)

		# Buscar cilindros + culatas acoplados a los cárteres de este ensamblaje
		var used_cyls: Dictionary = {}
		var normals_seen: Array[Vector3i] = []
		for cr in asm.crankcases:
			for n in dirs:
				var cyl_pos: Vector3i = cr.position + n * CELL_STEP
				if not cylinders_by_pos.has(cyl_pos) or used_cyls.has(cyl_pos):
					continue
				var cyl: PartConfig = cylinders_by_pos[cyl_pos]
				used_cyls[cyl_pos] = true
				var head_pos: Vector3i = cyl_pos + n * CELL_STEP
				if heads_by_pos.has(head_pos):
					var unit := CylinderUnit.new()
					unit.crankcase = cr
					unit.cylinder = cyl
					unit.head = heads_by_pos[head_pos]
					unit.normal = n
					asm.cylinders.append(unit)
					if not normals_seen.has(n):
						normals_seen.append(n)
					# Revisar colector de escape (373) adyacente a la culata
					for en in dirs:
						if exhausts_by_pos.has(head_pos + en * CELL_STEP):
							asm.has_muffler = true
				else:
					asm.incomplete_cylinders += 1

			# Revisar volante de inercia (374) coaxial al cárter
			for fw in flywheels:
				if GearsAnalyzer._same_axis(cr.direction, fw.direction):
					var fdelta := Vector3(fw.position - cr.position)
					var c_ax := GearsAnalyzer._direction_to_vec(cr.direction)
					if GearsAnalyzer._perp_distance(fdelta, c_ax) == 0 and absf(fdelta.dot(c_ax)) <= float(CELL_STEP) + 0.5:
						asm.has_flywheel = true

		_finalize_assembly(asm, normals_seen)
		assemblies.append(asm)

	return assemblies

static func _finalize_assembly(asm: EngineAssembly, normals_seen: Array[Vector3i]) -> void:
	var n_cyl: int = asm.cylinders.size()
	if n_cyl == 0:
		asm.layout = EngineLayout.NONE
		asm.torque_output = 0.0
		asm.summary = "⚠️ Bloque motor sin cilindros completos (falta cilindro o culata)"
		return

	if n_cyl == 1:
		asm.layout = EngineLayout.SINGLE
	elif normals_seen.size() == 1:
		asm.layout = EngineLayout.INLINE
	elif normals_seen.size() == 2 and normals_seen[0] == -normals_seen[1]:
		asm.layout = EngineLayout.BOXER
	else:
		asm.layout = EngineLayout.V_ANGLE

	var layout_mult: float = 1.0
	match asm.layout:
		EngineLayout.BOXER:   layout_mult = 1.06
		EngineLayout.V_ANGLE: layout_mult = 1.10

	asm.torque_output = float(n_cyl) * TORQUE_PER_CYLINDER * layout_mult
	asm.inertia_rate = 5.2 if asm.has_flywheel else clampf(7.5 - float(n_cyl) * 0.4, 4.2, 7.5)

	# Calcular fases de encendido en ciclo 4 tiempos [0, 4*PI)
	asm.firing_phases.clear()
	var step_4t: float = (4.0 * PI) / float(n_cyl)
	for i in range(n_cyl):
		var phase: float = fmod(float(i) * step_4t, 4.0 * PI)
		if asm.layout == EngineLayout.V_ANGLE and (i % 2 == 1):
			phase = fmod(phase + 0.35 * PI, 4.0 * PI)
		asm.cylinders[i].phase_offset_rad = phase
		asm.firing_phases.append(phase)

	var layout_tag: String = "L%d" % n_cyl
	match asm.layout:
		EngineLayout.SINGLE:  layout_tag = "Mono 1-Cil"
		EngineLayout.BOXER:   layout_tag = "Boxer B%d" % n_cyl
		EngineLayout.V_ANGLE: layout_tag = "V%d" % n_cyl

	asm.summary = "🔥 Motor %s (%d cil, %.0f Nm)" % [layout_tag, n_cyl, asm.torque_output]
