## hose_network_solver.gd
## Solucionador de redes de fluidos/potencia (FLUID_FUEL, FLUID_AIR, FLUID_HYDRAULIC)
## y ductos logísticos flexibles (ITEM_DUCT) entre máquinas no alineadas o estaciones fijas.

class_name HoseNetworkSolver
extends RefCounted

const PartPortSpec = preload("res://core/part_port_spec.gd")

class HoseRoute:
	var from_config: PartConfig
	var to_config: PartConfig
	var port_type: int = PartPortSpec.PortType.FLUID_FUEL
	var port_a: String = ""
	var port_b: String = ""

class NetworkResult:
	var fluid_routes: Array[HoseRoute] = []
	var item_routes: Array[HoseRoute] = []
	var supplied_positions: Dictionary = {} ## Vector3i -> Array[int] (PortTypes recibidos)

static func solve(all_configs: Array[PartConfig], hose_links: Array) -> NetworkResult:
	var res := NetworkResult.new()
	var by_pos: Dictionary = {}
	for c in all_configs:
		if not by_pos.has(c.position) or PartPortSpec.get_motor_family(c.part_type) != PartPortSpec.MotorFamily.NONE or c.part_type in [370, 371, 372, 375, 376]:
			by_pos[c.position] = c

	for h in hose_links:
		if not (h is Dictionary):
			continue
		var pa: Vector3i = h.get("a", Vector3i.ZERO)
		var pb: Vector3i = h.get("b", Vector3i.ZERO)
		if not by_pos.has(pa) or not by_pos.has(pb):
			continue
		var ptype: int = int(h.get("port_type", PartPortSpec.PortType.FLUID_FUEL))
		var route := HoseRoute.new()
		route.from_config = by_pos[pa]
		route.to_config = by_pos[pb]
		route.port_a = str(h.get("port_a", ""))
		route.port_b = str(h.get("port_b", ""))
		route.port_type = ptype

		if ptype == PartPortSpec.PortType.ITEM_DUCT:
			res.item_routes.append(route)
		else:
			res.fluid_routes.append(route)
			_mark_supplied(res.supplied_positions, pb, ptype)
			_mark_supplied(res.supplied_positions, pa, ptype)

	return res

static func _mark_supplied(dict: Dictionary, pos: Vector3i, ptype: int) -> void:
	if not dict.has(pos):
		dict[pos] = []
	var arr: Array = dict[pos]
	if not arr.has(ptype):
		arr.append(ptype)

## Transfiere ítems pendientes a través de ductos ITEM_DUCT entre máquinas/tolvas con inventario.
static func step_item_ducts(item_routes: Array[HoseRoute], machine_nodes_by_pos: Dictionary) -> int:
	var moved: int = 0
	for route in item_routes:
		var src: Node = machine_nodes_by_pos.get(route.from_config.position, null)
		var dst: Node = machine_nodes_by_pos.get(route.to_config.position, null)
		if src == null or dst == null:
			continue
		if src.has_method("pop_output_item") and dst.has_method("push_input_item"):
			var item: Variant = src.call("pop_output_item")
			if item != null:
				if bool(dst.call("push_input_item", item)):
					moved += 1
				elif src.has_method("push_input_item"):
					src.call("push_input_item", item)
	return moved
