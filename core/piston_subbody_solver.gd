## piston_subbody_solver.gd
## Particiona el grafo del vehículo separando en Sub-Cuerpos móviles (SubBody) las piezas
## conectadas únicamente a la punta activa (+Y local) de un pistón (92, 139, 140).
## Excepción: si el sub-grafo conectado a la punta tiene otro camino hacia el chasis
## mediante bloques normales (lazo cerrado), NO se separa.

class_name PistonSubbodySolver
extends RefCounted

const PartData = preload("res://core/part_data.gd")

static func get_piston_tip_step(direction: int) -> Vector3i:
	match direction:
		0: return Vector3i(0, 0, 3)   # NORTH (+Z)
		1: return Vector3i(3, 0, 0)   # EAST (+X)
		2: return Vector3i(0, 0, -3)  # SOUTH (-Z)
		3: return Vector3i(-3, 0, 0)  # WEST (-X)
		4: return Vector3i(0, 3, 0)   # UP (+Y)
		5: return Vector3i(0, -3, 0)  # DOWN (-Y)
	return Vector3i(0, 3, 0)

## Retorna { "main_configs": Array, "piston_bodies": Dictionary (PartConfig -> Array[PartConfig]) }
static func partition_piston_subbodies(configs: Array, graph: Node) -> Dictionary:
	var pistons: Array[PartConfig] = []
	var by_pos: Dictionary = {}
	for raw in configs:
		var c := raw as PartConfig
		if c == null:
			continue
		by_pos[c.position] = c
		if PartData.is_piston(c.part_type):
			pistons.append(c)

	if pistons.is_empty() or graph == null or not graph.has_method("get_connected_components"):
		return { "main_configs": configs.duplicate(), "piston_bodies": {} }

	# Construir adyacencia directa a partir de las posiciones ocupadas (vecinos cardinales ±3)
	var adj: Dictionary = {} # PartConfig -> Array[PartConfig]
	var dirs: Array[Vector3i] = [
		Vector3i(3, 0, 0), Vector3i(-3, 0, 0),
		Vector3i(0, 3, 0), Vector3i(0, -3, 0),
		Vector3i(0, 0, 3), Vector3i(0, 0, -3),
	]
	for raw in configs:
		var c := raw as PartConfig
		if c == null:
			continue
		var list: Array[PartConfig] = []
		for d in dirs:
			var nb_pos: Vector3i = c.position + d
			if by_pos.has(nb_pos):
				list.append(by_pos[nb_pos])
		adj[c] = list

	# Elegir una pieza ancla del chasis que NO sea punta de ningún pistón (priorizar bloque normal o motor)
	var tip_starts: Dictionary = {}
	for p in pistons:
		tip_starts[p.position + get_piston_tip_step(p.direction)] = true

	var root_anchor: PartConfig = null
	for raw in configs:
		var c := raw as PartConfig
		if c != null and not PartData.is_piston(c.part_type) and not tip_starts.has(c.position):
			root_anchor = c
			break
	if root_anchor == null:
		root_anchor = pistons[0]

	var piston_bodies: Dictionary = {}
	var claimed_sub: Dictionary = {}

	for p in pistons:
		var tip_pos: Vector3i = p.position + get_piston_tip_step(p.direction)
		if not by_pos.has(tip_pos):
			continue
		var tip_root: PartConfig = by_pos[tip_pos]
		if tip_root == root_anchor or PartData.is_piston(tip_root.part_type):
			continue

		# BFS desde tip_root bloqueando el paso por el pistón `p`
		var visited: Dictionary = { tip_root: true }
		var queue: Array[PartConfig] = [tip_root]
		var touches_main := false
		var sub_list: Array[PartConfig] = []

		while not queue.is_empty():
			var curr: PartConfig = queue.pop_front()
			sub_list.append(curr)
			if curr == root_anchor:
				touches_main = true
				break
			for nb in adj.get(curr, []):
				if nb == p:
					continue # No cruzar por el propio pistón
				if not visited.has(nb):
					visited[nb] = true
					queue.append(nb)

		# Excepción: si está conectado por otro sitio con un bloque normal, NO se separa
		if not touches_main and not sub_list.is_empty():
			piston_bodies[p] = sub_list
			for sc in sub_list:
				claimed_sub[sc] = true

	var main_configs: Array = []
	for raw in configs:
		var c := raw as PartConfig
		if c != null and not claimed_sub.has(c):
			main_configs.append(c)

	return { "main_configs": main_configs, "piston_bodies": piston_bodies }
