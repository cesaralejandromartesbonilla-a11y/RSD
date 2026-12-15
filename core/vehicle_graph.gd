## vehicle_graph.gd  [Autoload: VehicleGraph]
## Grafo del vehículo — el núcleo del sistema de ensamblaje.
## Equivalente de CarGraph de Screw Drivers.
##
## Cada pieza es un nodo. Cada conexión física es una arista.
## El nodo raíz (chasis) es obligatorio para que el vehículo sea válido.
## Las piezas sin ruta al raíz se eliminan (igual que deleteConnectedComponents en SD).

extends Node

# ─── Estructura de nodo ────────────────────────────────────────────────────
## Renombrado a VehicleNode para no chocar con la clase nativa GraphNode de Godot.
class VehicleNode:
	var config: PartConfig
	var neighbors: Array      ## Array[VehicleNode] — sin tipo para evitar recursión de inner class
	var health: float
	var max_health: float
	var armor: float
	var intact: bool = true

	func _init(c: PartConfig) -> void:
		config     = c
		max_health = PartData.get_props(c.part_type).max_health
		armor      = PartData.get_props(c.part_type).armor
		health     = max_health
		neighbors  = []

	func add_neighbor(n: VehicleNode) -> void:
		if not neighbors.has(n):
			neighbors.append(n)

	func remove_neighbor(n: VehicleNode) -> void:
		neighbors.erase(n)

const InputSystem = preload("res://core/input_system.gd")
const ChainLinkSolver = preload("res://core/chain_link_solver.gd")

# ─── Estado del grafo ──────────────────────────────────────────────────────
## Todos los nodos del vehículo. Clave = hash de PartConfig.
var _nodes: Dictionary = {}    ## int → VehicleNode
## Mapa espacial de micro-voxeles ocupados. Clave = micro-voxel Vector3i -> Array[PartConfig].
var _voxel_occupancy: Dictionary = {} ## Vector3i -> Array[PartConfig]
var _root:  VehicleNode = null ## chasis / nodo raíz

var total_weight: float = 0.0
var is_fully_repaired: bool = true
var chain_links: Array = [] ## Array[Dictionary] { "a": Vector3i, "b": Vector3i }
var track_links: Array = [] ## Array[Dictionary] { "a": Vector3i, "b": Vector3i }
var hose_links: Array = []  ## Array[Dictionary] { "a", "port_a", "b", "port_b", "port_type" }
var part_settings: Dictionary = {} ## Vector3i -> Dictionary (ajustes configurables por bloque)
var fuel_consumption_enabled: bool = false

func _find_chain_sprocket_at(pos: Vector3i) -> PartConfig:
	for node in _nodes.values():
		var c: PartConfig = node.config
		if c != null and c.position == pos and PartData.is_gear(c.part_type):
			return c
	return null

func _find_wheel_at(pos: Vector3i) -> PartConfig:
	for node in _nodes.values():
		var c: PartConfig = node.config
		if c != null and c.position == pos and PartData.is_wheel(c.part_type):
			return c
	return null

func add_chain_link(pos_a: Vector3i, pos_b: Vector3i) -> bool:
	var cfg_a: PartConfig = _find_chain_sprocket_at(pos_a)
	var cfg_b: PartConfig = _find_chain_sprocket_at(pos_b)
	if not ChainLinkSolver.are_sprockets_chainable(cfg_a, cfg_b):
		return false
	for pair in chain_links:
		var pa: Vector3i = pair.get("a", Vector3i.ZERO)
		var pb: Vector3i = pair.get("b", Vector3i.ZERO)
		if (pa == pos_a and pb == pos_b) or (pa == pos_b and pb == pos_a):
			return true
	chain_links.append({ "a": pos_a, "b": pos_b })
	# Unir ambos piñones como vecinos en el grafo para evitar islas huérfanas
	var na: VehicleNode = null
	var nb: VehicleNode = null
	for node in _nodes.values():
		if node.config == cfg_a:
			na = node
		elif node.config == cfg_b:
			nb = node
	if na != null and nb != null:
		na.add_neighbor(nb)
		nb.add_neighbor(na)
	return true

func remove_chain_links_at(pos: Vector3i) -> void:
	for i in range(chain_links.size() - 1, -1, -1):
		var pair: Dictionary = chain_links[i]
		if pair.get("a", Vector3i.ZERO) == pos or pair.get("b", Vector3i.ZERO) == pos:
			chain_links.remove_at(i)
	for i in range(track_links.size() - 1, -1, -1):
		var tpair: Dictionary = track_links[i]
		if tpair.get("a", Vector3i.ZERO) == pos or tpair.get("b", Vector3i.ZERO) == pos:
			track_links.remove_at(i)
	for i in range(hose_links.size() - 1, -1, -1):
		var hpair: Dictionary = hose_links[i]
		if hpair.get("a", Vector3i.ZERO) == pos or hpair.get("b", Vector3i.ZERO) == pos:
			hose_links.remove_at(i)
	part_settings.erase(pos)

func get_part_settings(pos: Vector3i) -> Dictionary:
	return part_settings.get(pos, {})

func set_part_setting(pos: Vector3i, key: String, value: Variant) -> void:
	if not part_settings.has(pos):
		part_settings[pos] = {}
	part_settings[pos][key] = value

func add_hose_link(pos_a: Vector3i, port_a: String, pos_b: Vector3i, port_b: String, port_type: int) -> bool:
	if pos_a == pos_b:
		return false
	for h in hose_links:
		var ha: Vector3i = h.get("a", Vector3i.ZERO)
		var hb: Vector3i = h.get("b", Vector3i.ZERO)
		if ((ha == pos_a and hb == pos_b) or (ha == pos_b and hb == pos_a)) and int(h.get("port_type", -1)) == port_type:
			return true
	hose_links.append({
		"a": pos_a, "port_a": port_a,
		"b": pos_b, "port_b": port_b,
		"port_type": port_type
	})
	return true

func add_track_link(pos_a: Vector3i, pos_b: Vector3i) -> bool:
	var cfg_a: PartConfig = _find_wheel_at(pos_a)
	var cfg_b: PartConfig = _find_wheel_at(pos_b)
	if not ChainLinkSolver.are_wheels_trackable(cfg_a, cfg_b):
		return false
	for pair in track_links:
		var pa: Vector3i = pair.get("a", Vector3i.ZERO)
		var pb: Vector3i = pair.get("b", Vector3i.ZERO)
		if (pa == pos_a and pb == pos_b) or (pa == pos_b and pb == pos_a):
			return true
	track_links.append({ "a": pos_a, "b": pos_b })
	return true

## Bus de Entradas y Reacciones (Inspirado en Trailmakers / Etapa 3)
var input_bus: InputSystem.InputBus = InputSystem.InputBus.new()

# Señales
signal part_added(config: PartConfig)
signal part_removed(config: PartConfig)
signal graph_changed()
signal parts_changed()

# ─── API de construcción ───────────────────────────────────────────────────
## Comprueba si una pieza puede colocarse sin solapar micro-voxeles ya ocupados.
## Excepción mecánica legítima: Engranajes acoplados coplanarmente comparten la zona de paso de dientes.
## ignore_part permite excluir una pieza previa durante operaciones de reemplazo atómico (Extensor / Cincel).
func can_place_part(config: PartConfig, ignore_part: PartConfig = null) -> bool:
	if config == null:
		return false
	var voxels: Array[Vector3i] = config.get_occupied_voxels()
	if voxels.is_empty():
		return false
	for v in voxels:
		if _voxel_occupancy.has(v):
			var occupying_parts: Array = _voxel_occupancy[v]
			for raw in occupying_parts:
				var other: PartConfig = raw as PartConfig
				if other == null or other == config or other == ignore_part:
					continue
				# Engranajes que engranan coplanarmente comparten legítimamente la zona de paso de dientes
				if PartData.is_gear(config.part_type) and PartData.is_gear(other.part_type):
					if GearsAnalyzer.can_mesh(config, other):
						continue
				return false
	return true

## Reemplaza atómicamente una pieza existente por una modificada (usado por Extensor y Cincel).
func replace_part(old_config: PartConfig, new_config: PartConfig) -> bool:
	if old_config == null or new_config == null:
		return false
	if not can_place_part(new_config, old_config):
		return false

	# Preservar cables asignados a la pieza que se modifica
	var preserved_wires: Array = []
	if input_bus != null:
		for w in input_bus.wires:
			if w.target_pos == old_config.position:
				var w_clone := InputSystem.InputWire.new(w.source_id, new_config.position, w.target_port, w.inverted, w.multiplier)
				w_clone.is_toggle = w.is_toggle
				preserved_wires.append(w_clone)

	remove_part(old_config, false)
	var ok: bool = add_part(new_config)
	if ok and input_bus != null:
		for pw in preserved_wires:
			input_bus.add_wire(pw)
	return ok

## Añade una pieza al grafo. Si es la primera, se convierte en raíz.
## Devuelve false si colisiona con algún micro-voxel ya ocupado.
func add_part(config: PartConfig) -> bool:
	if not can_place_part(config):
		return false

	var h: int = config.compute_hash()
	var node := VehicleNode.new(config)
	_nodes[h] = node

	var voxels: Array[Vector3i] = config.get_occupied_voxels()
	for v in voxels:
		if not _voxel_occupancy.has(v):
			var arr: Array[PartConfig] = []
			_voxel_occupancy[v] = arr
		(_voxel_occupancy[v] as Array).append(config)

	total_weight += PartData.get_mass(config.part_type)

	if _root == null:
		_root = node

	_connect_to_neighbors(node)

	part_added.emit(config)
	parts_changed.emit()
	graph_changed.emit()
	return true

## Elimina una pieza del grafo y libera sus micro-voxeles ocupados.
## structural_check=false (por defecto): solo borra ESA pieza. Las islas desconectadas se preservan
## y se instanciarán como entidades/vehículos físicos separados en el modo conducción.
## structural_check=true: poda en cascada (para casos especiales o daño estructural total).
func remove_part(config: PartConfig, structural_check: bool = false) -> bool:
	if config == null:
		return false
	var h: int = config.compute_hash()
	if not _nodes.has(h):
		return false

	var node: VehicleNode = _nodes[h]

	# Desvincular de todos los vecinos
	for nb in node.neighbors:
		(nb as VehicleNode).remove_neighbor(node)
	node.neighbors.clear()
	_nodes.erase(h)

	# Liberar sus micro-voxeles ocupados
	var voxels: Array[Vector3i] = config.get_occupied_voxels()
	for v in voxels:
		if _voxel_occupancy.has(v):
			var list: Array = _voxel_occupancy[v]
			list.erase(config)
			if list.is_empty():
				_voxel_occupancy.erase(v)

	total_weight -= PartData.get_mass(config.part_type)

	if input_bus != null:
		input_bus.remove_wires_for_target(config.position)
	if _central_module_override == config:
		_central_module_override = null

	# Promover nueva raíz si era la raíz
	if node == _root:
		_root = _nodes.values()[0] if not _nodes.is_empty() else null

	# Propagar la eliminación de islas desconectadas
	if structural_check:
		_remove_disconnected()

	is_fully_repaired = false
	part_removed.emit(config)
	parts_changed.emit()
	graph_changed.emit()
	return true

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		clear()

## Vacía el grafo completamente.
func clear() -> void:
	for node in _nodes.values():
		if node != null:
			(node as VehicleNode).neighbors.clear()
	_nodes.clear()
	_voxel_occupancy.clear()
	_root = null
	total_weight = 0.0
	is_fully_repaired = true
	if input_bus != null:
		input_bus.wires.clear()
	_central_module_override = null
	parts_changed.emit()
	graph_changed.emit()

## Devuelve el bus de entradas y reacciones
func get_input_bus() -> InputSystem.InputBus:
	if input_bus == null:
		input_bus = InputSystem.InputBus.new()
	return input_bus

## Serializa los cables de entrada del vehículo
func get_input_wires() -> Array[Dictionary]:
	return get_input_bus().serialize_wires()

## Restaura los cables de entrada del vehículo
func set_input_wires(data: Array) -> void:
	get_input_bus().deserialize_wires(data)

## Módulo Central de Control (Cabina / Asiento del Jugador)
var _central_module_override: PartConfig = null

func get_central_module() -> PartConfig:
	if _central_module_override != null and has_part(_central_module_override):
		return _central_module_override
	if _root != null:
		return _root.config
	var all_cfgs := get_all_configs()
	if not all_cfgs.is_empty():
		for raw in all_cfgs:
			var cfg := raw as PartConfig
			if PartData.is_structure(cfg.part_type):
				return cfg
		return all_cfgs[0] as PartConfig
	return null

func set_central_module(cfg: PartConfig) -> void:
	if cfg != null and has_part(cfg):
		_central_module_override = cfg
		graph_changed.emit()

## Serializa el estado completo actual del vehículo para el sistema de Deshacer/Rehacer (Undo/Redo)
func serialize_to_snapshot() -> Array[PartConfig]:
	var snapshot: Array[PartConfig] = []
	for node in _nodes.values():
		snapshot.append((node as VehicleNode).config.clone())
	return snapshot

## Restaura el grafo a partir de un snapshot de historial
func restore_from_snapshot(snapshot: Array) -> void:
	clear()
	for raw in snapshot:
		var cfg := raw as PartConfig
		if cfg != null:
			add_part(cfg.clone())

# ─── Consultas ─────────────────────────────────────────────────────────────
func has_part(config: PartConfig) -> bool:
	return _nodes.has(config.compute_hash())

## Devuelve la configuración de la pieza que ocupa el micro-voxel dado, o null si está libre.
func get_part_at_voxel(voxel: Vector3i) -> PartConfig:
	if _voxel_occupancy.has(voxel):
		var list: Array = _voxel_occupancy[voxel]
		if not list.is_empty():
			return list[0] as PartConfig
	return null

## Devuelve el VehicleNode de una pieza, o null si no existe.
## (Renombrado desde get_node para no colisionar con Node.get_node())
func get_vehicle_node(config: PartConfig) -> VehicleNode:
	var h: int = config.compute_hash()
	return _nodes.get(h, null)

func get_all_configs() -> Array:
	var result: Array = []
	for node in _nodes.values():
		result.append((node as VehicleNode).config)
	return result

func get_parts() -> Array:
	return get_all_configs()

func size() -> int:
	return _nodes.size()

## Devuelve una lista de arrays con las configuraciones (PartConfig) de cada isla o componente conexa.
## La componente con más piezas (o que contiene a _root) va primera en la lista.
func get_connected_components() -> Array:
	if _nodes.is_empty():
		return []

	var visited_all: Dictionary = {}
	var components: Array = []

	for node in _nodes.values():
		var vn := node as VehicleNode
		var key: int = vn.config.compute_hash()
		if visited_all.has(key):
			continue

		var comp_map: Dictionary = {}
		_bfs(vn, comp_map)

		var comp_configs: Array[PartConfig] = []
		for comp_key in comp_map:
			comp_configs.append((_nodes[comp_key] as VehicleNode).config)
			visited_all[comp_key] = true
		components.append(comp_configs)

	if components.is_empty():
		return []

	# Ordenar de mayor a menor tamaño; en empate, la que contenga a _root tiene prioridad
	components.sort_custom(func(a: Array, b: Array) -> bool:
		if a.size() != b.size():
			return a.size() > b.size()
		if _root != null:
			for raw in a:
				var c := raw as PartConfig
				if c.compute_hash() == _root.config.compute_hash():
					return true
		return false
	)
	return components

func part_count() -> int:
	return _nodes.size()

func is_valid() -> bool:
	return _root != null and _nodes.size() > 0

## Verifica si una pieza nueva propuesta tiene conexión física/adyacente con el grafo existente.
## Si el grafo está vacío, retorna true.
func is_part_connected_to_graph(config: PartConfig) -> bool:
	if _nodes.is_empty():
		return true
	if config == null:
		return false

	var offsets: Array[Vector3i] = [
		Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]
	var voxels: Array[Vector3i] = config.get_occupied_voxels()
	for v in voxels:
		for off in offsets:
			var nv: Vector3i = v + off
			if _voxel_occupancy.has(nv):
				return true
	return false

## Elimina todas las islas secundarias/desconectadas del grafo, preservando únicamente la componente principal.
## Retorna la lista de piezas sueltas que fueron eliminadas.
func prune_loose_parts() -> Array[PartConfig]:
	var components: Array = get_connected_components()
	if components.size() <= 1:
		return []

	var removed_configs: Array[PartConfig] = []
	for idx in range(1, components.size()):
		var sec_comp: Array = components[idx]
		for raw in sec_comp:
			var cfg := raw as PartConfig
			removed_configs.append(cfg)
			remove_part(cfg, false)

	return removed_configs

# ─── Sistema de daño ───────────────────────────────────────────────────────
func apply_damage(world_pos_relative: Vector3, damage: float, _damage_dir: Vector3) -> Array:
	if _root == null or _nodes.size() <= 1:
		return []

	var target_node: VehicleNode = null
	var min_dist: float = INF
	for node in _nodes.values():
		var vn := node as VehicleNode
		var pos := Vector3(vn.config.position)
		var d: float = pos.distance_to(world_pos_relative)
		# Ignorar bombas (PartType.PART_WEAPON_BOMB = 90)
		if d < min_dist and vn.config.part_type != 90:
			min_dist = d
			target_node = vn

	if target_node == null:
		return []
	return _damage_node(target_node, damage)

func _damage_node(node: VehicleNode, damage: float) -> Array:
	var destroyed: Array = []
	var effective_damage: float = max(0.0, damage - node.armor)

	if effective_damage >= node.health:
		var overflow: float = effective_damage - node.health
		node.health = 0.0
		node.intact = false
		destroyed.append(node.config)

		var live_neighbors: Array = node.neighbors.filter(func(n): return (n as VehicleNode).intact)
		if live_neighbors.size() > 0:
			var per_nb: float = overflow / float(live_neighbors.size())
			for nb in live_neighbors:
				var vn := nb as VehicleNode
				var nb_dmg: float = per_nb
				# Ruedas absorben mucho daño (igual que Screw Drivers)
				if PartData.is_wheel(vn.config.part_type):
					nb_dmg = 2000.0
				destroyed.append_array(_damage_node(vn, nb_dmg))

		_detach_node(node)
		_remove_disconnected()
		is_fully_repaired = false
		total_weight -= PartData.get_mass(node.config.part_type)
		part_removed.emit(node.config)
		graph_changed.emit()
	else:
		node.health -= effective_damage

	return destroyed

# ─── Serialización (blueprint) ─────────────────────────────────────────────
func to_blueprint_string() -> String:
	var lines: PackedStringArray = []
	for node in _nodes.values():
		lines.append((node as VehicleNode).config.to_file_string())
	return "\n".join(lines)

func from_blueprint_string(s: String) -> bool:
	clear()
	var lines := s.split("\n", false)
	for line in lines:
		line = line.strip_edges()
		if line.is_empty():
			continue
		var cfg := PartConfig.from_file_string(line)
		if cfg == null:
			return false
		add_part(cfg)
	return true

# ─── Internos ──────────────────────────────────────────────────────────────
## Determina si dos piezas pueden formar una unión estructural física válida.
## Los engranajes y ruedas NUNCA se sueldan rígidamente a un bloque de chasis ni entre sí;
## requieren un eje de transmisión (o motor coaxial) para montarse en el vehículo.
static func can_parts_mechanically_connect(a: PartConfig, b: PartConfig) -> bool:
	if a == null or b == null:
		return false

	var a_gear: bool = PartData.is_gear(a.part_type)
	var b_gear: bool = PartData.is_gear(b.part_type)
	var a_wheel: bool = PartData.is_wheel(a.part_type)
	var b_wheel: bool = PartData.is_wheel(b.part_type)
	var a_struct: bool = PartData.is_structure(a.part_type)
	var b_struct: bool = PartData.is_structure(b.part_type)

	# 1. Un engranaje NUNCA se suelda directamente a la pared de un bloque de chasis ni a una rueda
	if (a_gear and (b_struct or b_wheel)) or (b_gear and (a_struct or a_wheel)):
		return false

	# 2. Una rueda NUNCA se suelda directamente a la pared de un bloque de chasis ni a un engranaje
	# Excepción: una rueda SÍ puede acoplarse al cardán de una suspensión o a un freno colineal
	if a_wheel and (PartData.is_suspension(b.part_type) or PartData.is_brake(b.part_type)):
		return _is_axle_mounting_wheel(b, a)
	if b_wheel and (PartData.is_suspension(a.part_type) or PartData.is_brake(a.part_type)):
		return _is_axle_mounting_wheel(a, b)
	if (a_wheel and (b_struct or b_gear)) or (b_wheel and (a_struct or a_gear)):
		return false

	# 3. Dos engranajes engranados transmiten giro dinámicamente, pero no forman una barra rígida soldada
	if a_gear and b_gear:
		return false

	# 4. Dos ruedas no se sueldan entre sí
	if a_wheel and b_wheel:
		return false

	# 5. Un engranaje solo se monta sobre un eje que pase por su orificio central coaxial
	if a_gear and PartData.is_axle(b.part_type):
		return _is_axle_mounting_gear(b, a)
	if b_gear and PartData.is_axle(a.part_type):
		return _is_axle_mounting_gear(a, b)

	# 6. Una rueda solo se monta sobre un eje que conecte con su centro/buje colineal
	if a_wheel and PartData.is_axle(b.part_type):
		return _is_axle_mounting_wheel(b, a)
	if b_wheel and PartData.is_axle(a.part_type):
		return _is_axle_mounting_wheel(a, b)

	return true

static func _is_axle_mounting_gear(axle: PartConfig, gear: PartConfig) -> bool:
	var g_fwd := Vector3(PartConfig.get_direction_vector(gear.direction))
	var a_fwd := Vector3(PartConfig.get_direction_vector(axle.direction))
	# Ejes colineales / paralelos
	if not g_fwd.cross(a_fwd).is_zero_approx():
		return false
	var diff := Vector3(gear.position - axle.position)
	if not diff.cross(g_fwd).is_zero_approx():
		return false
	var axle_len: int = maxi(1, axle.length_in_voxels)
	var half_len: int = axle_len / 2
	var dist: float = absf(diff.dot(g_fwd))
	return dist <= float(half_len + 1)

static func _is_axle_mounting_wheel(axle: PartConfig, wheel: PartConfig) -> bool:
	var a_fwd := Vector3(PartConfig.get_direction_vector(axle.direction))
	var diff := Vector3(wheel.position - axle.position)
	# Colinealidad con el eje de rotación
	if not diff.cross(a_fwd).is_zero_approx():
		return false
	var axle_len: int = maxi(1, axle.length_in_voxels)
	var half_len: int = axle_len / 2
	var dist: float = absf(diff.dot(a_fwd))
	return dist <= float(half_len + 3)

static func _is_motor_mounting_gear(motor: PartConfig, gear: PartConfig) -> bool:
	var m_fwd := Vector3(PartConfig.get_direction_vector(motor.direction))
	var g_fwd := Vector3(PartConfig.get_direction_vector(gear.direction))
	if not m_fwd.cross(g_fwd).is_zero_approx():
		return false
	var delta := Vector3(gear.position - motor.position)
	if not delta.cross(m_fwd).is_zero_approx():
		return false
	var along: float = delta.dot(m_fwd)
	return along >= -0.5 and along <= 3.5

func _connect_to_neighbors(node: VehicleNode) -> void:
	var offsets: Array[Vector3i] = [
		Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]
	var connected_configs: Dictionary = {}
	var voxels: Array[Vector3i] = node.config.get_occupied_voxels()
	for v in voxels:
		for off in offsets:
			var nv: Vector3i = v + off
			if _voxel_occupancy.has(nv):
				for raw_other in _voxel_occupancy[nv]:
					var other_cfg: PartConfig = raw_other as PartConfig
					if other_cfg != null and other_cfg != node.config and not connected_configs.has(other_cfg):
						if can_parts_mechanically_connect(node.config, other_cfg):
							connected_configs[other_cfg] = true
							var other_node: VehicleNode = _nodes.get(other_cfg.compute_hash(), null)
							if other_node != null:
								node.add_neighbor(other_node)
								other_node.add_neighbor(node)

	# Conexión directa coaxial de engranaje a motor o eje pasante
	if PartData.is_gear(node.config.part_type):
		for other_node in _nodes.values():
			var oc: PartConfig = (other_node as VehicleNode).config
			if PartData.is_motor(oc.part_type) and _is_motor_mounting_gear(oc, node.config):
				node.add_neighbor(other_node)
				(other_node as VehicleNode).add_neighbor(node)
			elif PartData.is_axle(oc.part_type) and _is_axle_mounting_gear(oc, node.config):
				node.add_neighbor(other_node)
				(other_node as VehicleNode).add_neighbor(node)
	elif PartData.is_motor(node.config.part_type):
		for other_node in _nodes.values():
			var oc: PartConfig = (other_node as VehicleNode).config
			if PartData.is_gear(oc.part_type) and _is_motor_mounting_gear(node.config, oc):
				node.add_neighbor(other_node)
				(other_node as VehicleNode).add_neighbor(node)
	elif PartData.is_axle(node.config.part_type):
		for other_node in _nodes.values():
			var oc: PartConfig = (other_node as VehicleNode).config
			if PartData.is_gear(oc.part_type) and _is_axle_mounting_gear(node.config, oc):
				node.add_neighbor(other_node)
				(other_node as VehicleNode).add_neighbor(node)

func _find_node_at(pos: Vector3i) -> VehicleNode:
	for node in _nodes.values():
		var vn := node as VehicleNode
		if vn.config.position == pos:
			return vn
	return null

func _detach_node(node: VehicleNode) -> void:
	for nb in node.neighbors:
		(nb as VehicleNode).remove_neighbor(node)
	node.neighbors.clear()
	for v in node.config.get_occupied_voxels():
		if _voxel_occupancy.has(v):
			var list: Array = _voxel_occupancy[v]
			list.erase(node.config)
			if list.is_empty():
				_voxel_occupancy.erase(v)
	var h: int = node.config.compute_hash()
	_nodes.erase(h)

## Elimina componentes desconectados del cuerpo principal del vehículo.
func _remove_disconnected() -> void:
	if _nodes.is_empty():
		_root = null
		return

	var visited_all: Dictionary = {}
	var components: Array[Array] = []

	for node in _nodes.values():
		var vn := node as VehicleNode
		var key: int = vn.config.compute_hash()
		if visited_all.has(key):
			continue
		var comp_map: Dictionary = {}
		_bfs(vn, comp_map)
		var comp_list: Array = []
		for comp_key in comp_map:
			comp_list.append(_nodes[comp_key])
			visited_all[comp_key] = true
		components.append(comp_list)

	if components.is_empty():
		_root = null
		return

	# Si solo hay una componente conexa, el vehículo está íntegro
	if components.size() == 1:
		if _root == null or not _nodes.has(_root.config.compute_hash()):
			_root = components[0][0] as VehicleNode
		return

	# Seleccionar la componente principal (mayor tamaño; en empate, la que conserve a _root)
	var main_comp: Array = components[0]
	for comp in components:
		if comp.size() > main_comp.size():
			main_comp = comp
		elif comp.size() == main_comp.size() and _root != null:
			for n in comp:
				if (n as VehicleNode) == _root:
					main_comp = comp
					break

	_root = main_comp[0] as VehicleNode

	var keep_keys: Dictionary = {}
	for n in main_comp:
		keep_keys[(n as VehicleNode).config.compute_hash()] = true

	# Eliminar todas las islas desconectadas y notificar
	var to_remove: Array = []
	for key in _nodes:
		if not keep_keys.has(key):
			to_remove.append(key)

	for key in to_remove:
		var vn := _nodes[key] as VehicleNode
		for nb in vn.neighbors:
			(nb as VehicleNode).remove_neighbor(vn)
		vn.neighbors.clear()
		for v in vn.config.get_occupied_voxels():
			if _voxel_occupancy.has(v):
				var list: Array = _voxel_occupancy[v]
				list.erase(vn.config)
				if list.is_empty():
					_voxel_occupancy.erase(v)
		part_removed.emit(vn.config)
		total_weight -= PartData.get_mass(vn.config.part_type)
		_nodes.erase(key)

func _bfs(start: VehicleNode, visited: Dictionary) -> void:
	var queue: Array = [start]
	var h: int = start.config.compute_hash()
	visited[h] = true
	while not queue.is_empty():
		var current := queue.pop_front() as VehicleNode
		for nb in current.neighbors:
			var vn := nb as VehicleNode
			var nb_h: int = vn.config.compute_hash()
			if not visited.has(nb_h) and _nodes.has(nb_h):
				visited[nb_h] = true
				queue.append(vn)
