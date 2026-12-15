## fluid_tank_solver.gd
## Solucionador de tanques de fluidos modulares (PART_FLUID_TANK = 375).
## Agrupa tanques adyacentes mediante BFS en un único TankCluster cuya capacidad
## y volumen actual se comparten entre todos los bloques vecinos conectados.

class_name FluidTankSolver
extends RefCounted

const LITER_PER_BLOCK: float = 100.0
const CELL_STEP: int = 3

class TankCluster:
	var blocks: Array[PartConfig] = []
	var fluid_type: String = "water"
	var capacity_liters: float = 0.0
	var current_liters: float = 0.0

	func get_fill_ratio() -> float:
		return clampf(current_liters / maxf(1.0, capacity_liters), 0.0, 1.0)

	func consume(liters: float) -> bool:
		if liters <= 0.0:
			return true
		if current_liters + 0.0001 < liters:
			return false
		current_liters = maxf(0.0, current_liters - liters)
		return true

	func fill(liters: float) -> float:
		var space: float = maxf(0.0, capacity_liters - current_liters)
		var added: float = minf(space, maxf(0.0, liters))
		current_liters += added
		return added

static func solve_clusters(all_configs: Array[PartConfig], start_full: bool = true, graph: Node = null) -> Array[TankCluster]:
	var by_pos: Dictionary = {}
	for c in all_configs:
		if c.part_type == 375:
			by_pos[c.position] = c

	if by_pos.is_empty():
		return []

	var clusters: Array[TankCluster] = []
	var visited: Dictionary = {}
	var dirs: Array[Vector3i] = [
		Vector3i(CELL_STEP, 0, 0), Vector3i(-CELL_STEP, 0, 0),
		Vector3i(0, CELL_STEP, 0), Vector3i(0, -CELL_STEP, 0),
		Vector3i(0, 0, CELL_STEP), Vector3i(0, 0, -CELL_STEP),
	]

	for pos_key in by_pos.keys():
		if visited.has(pos_key):
			continue
		var cluster := TankCluster.new()
		var queue: Array[Vector3i] = [pos_key]
		visited[pos_key] = true

		while not queue.is_empty():
			var curr: Vector3i = queue.pop_front()
			var blk: PartConfig = by_pos[curr]
			cluster.blocks.append(blk)
			if graph != null and graph.has_method("get_part_settings"):
				var pset: Dictionary = graph.call("get_part_settings", blk.position)
				var ft: String = str(pset.get("fluid_type", "water"))
				if ft != "water":
					cluster.fluid_type = ft
			for d in dirs:
				var nb: Vector3i = curr + d
				if by_pos.has(nb) and not visited.has(nb):
					visited[nb] = true
					queue.append(nb)

		cluster.capacity_liters = float(cluster.blocks.size()) * LITER_PER_BLOCK
		cluster.current_liters = cluster.capacity_liters if start_full else 0.0
		clusters.append(cluster)

	return clusters
