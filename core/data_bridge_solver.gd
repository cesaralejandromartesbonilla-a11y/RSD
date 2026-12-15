## data_bridge_solver.gd
## Resuelve conectividad lógica/datos (PortType.DATA_BUS = 6) entre islas o sub-cuerpos
## usando conectores PART_DATA_BRIDGE (376) enlazados por mangueras.

class_name DataBridgeSolver
extends RefCounted

const PartPortSpec = preload("res://core/part_port_spec.gd")
const PartData = preload("res://core/part_data.gd")

## Retorna los índices de islas (0..islands.size()-1) alcanzables desde la isla 0 vía DATA_BUS.
static func get_data_linked_island_indices(islands: Array, hose_links: Array) -> Array[int]:
	if islands.is_empty():
		return []
	var island_by_pos: Dictionary = {}
	var bridge_positions: Dictionary = {}
	for idx in range(islands.size()):
		for raw in islands[idx]:
			var c := raw as PartConfig
			if c != null:
				island_by_pos[c.position] = idx
				if PartData.is_data_bridge(c.part_type):
					bridge_positions[c.position] = true

	# Grafo de islas conectadas por mangueras DATA_BUS entre conectores 376
	var adj: Dictionary = {}
	for h in hose_links:
		if not (h is Dictionary):
			continue
		if int(h.get("port_type", -1)) != PartPortSpec.PortType.DATA_BUS:
			continue
		var pa: Vector3i = h.get("a", Vector3i.ZERO)
		var pb: Vector3i = h.get("b", Vector3i.ZERO)
		if not bridge_positions.has(pa) or not bridge_positions.has(pb):
			continue
		if not island_by_pos.has(pa) or not island_by_pos.has(pb):
			continue
		var ia: int = int(island_by_pos[pa])
		var ib: int = int(island_by_pos[pb])
		if not adj.has(ia): adj[ia] = []
		if not adj.has(ib): adj[ib] = []
		if not adj[ia].has(ib): adj[ia].append(ib)
		if not adj[ib].has(ia): adj[ib].append(ia)

	var linked: Array[int] = [0]
	var queue: Array[int] = [0]
	while not queue.is_empty():
		var curr: int = queue.pop_front()
		for nb in adj.get(curr, []):
			if not linked.has(nb):
				linked.append(nb)
				queue.append(nb)
	return linked
