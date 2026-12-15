## chain_tool.gd
## Subherramienta de taller desacoplada para:
##   1. Conectar cualquier par de engranajes coplanares con una Cadena (línea recta).
##   2. Generar cintas de Oruga de Tanque usando ruedas actuales (evita crear bloques extra).

class_name ChainTool
extends RefCounted

const ChainLinkSolver = preload("res://core/chain_link_solver.gd")
const ChainMeshBuilder = preload("res://core/meshes/chain_mesh_builder.gd")
const PartData = preload("res://core/part_data.gd")

var pending_pos: Vector3i = Vector3i(999999, 999999, 999999)
var pending_kind: String = "" # "gear" o "wheel"
var has_pending: bool = false

func reset() -> void:
	has_pending = false
	pending_kind = ""
	pending_pos = Vector3i(999999, 999999, 999999)

func _find_target_part(graph: Node, pos: Vector3i) -> PartConfig:
	if graph == null or not graph.has_method("get_all_configs"):
		return null
	var fallback: PartConfig = null
	for raw in graph.call("get_all_configs"):
		var c := raw as PartConfig
		if c == null or c.position != pos:
			continue
		if PartData.is_gear(c.part_type) or PartData.is_wheel(c.part_type):
			return c
		fallback = c
	return fallback

func handle_part_click(graph: Node, cfg_or_pos: Variant) -> Dictionary:
	var cfg: PartConfig = null
	if cfg_or_pos is PartConfig:
		cfg = cfg_or_pos
	elif cfg_or_pos is Vector3i:
		cfg = _find_target_part(graph, cfg_or_pos)
	if cfg == null:
		reset()
		return { "ok": false, "message": "⛓️ Selecciona un engranaje o una rueda" }

	var kind: String = ""
	if PartData.is_gear(cfg.part_type):
		kind = "gear"
	elif PartData.is_wheel(cfg.part_type):
		kind = "wheel"
	else:
		reset()
		return { "ok": false, "message": "⚠️ Solo se pueden enlazar engranajes (cadena) o ruedas (oruga)" }

	if not has_pending:
		pending_pos = cfg.position
		pending_kind = kind
		has_pending = true
		var label := "engranaje" if kind == "gear" else "rueda"
		return { "ok": true, "message": "⛓️ Primer %s seleccionado; elige el segundo coplanar" % label }

	if cfg.position == pending_pos:
		reset()
		return { "ok": false, "message": "Selección cancelada" }

	if kind != pending_kind:
		reset()
		return { "ok": false, "message": "⚠️ Ambas piezas deben ser del mismo tipo (2 engranajes o 2 ruedas)" }

	var first_cfg: PartConfig = _find_target_part(graph, pending_pos)
	var start_pos: Vector3i = pending_pos
	reset()

	if kind == "gear":
		if not ChainLinkSolver.are_sprockets_chainable(first_cfg, cfg):
			return { "ok": false, "message": "⚠️ Los engranajes deben compartir eje y ser coplanares" }
		var ok_c: bool = bool(graph.call("add_chain_link", start_pos, cfg.position))
		return { "ok": ok_c, "message": "⛓️ Cadena enlazada entre engranajes" if ok_c else "No se pudo enlazar" }
	else:
		if not ChainLinkSolver.are_wheels_trackable(first_cfg, cfg):
			return { "ok": false, "message": "⚠️ Las ruedas deben compartir eje paralelo y ser coplanares" }
		var ok_t: bool = bool(graph.call("add_track_link", start_pos, cfg.position))
		return { "ok": ok_t, "message": "🛡️ Oruga de tanque generada entre ruedas" if ok_t else "No se pudo generar oruga" }

static func rebuild_preview_visuals(container: Node3D, graph: Node, micro_cell_size: float) -> void:
	if container == null or graph == null:
		return
	for ch in container.get_children():
		ch.queue_free()
	var configs: Array[PartConfig] = []
	for raw in graph.call("get_all_configs"):
		configs.append(raw as PartConfig)

	if "chain_links" in graph:
		var resolved := ChainLinkSolver.resolve_links(configs, graph.chain_links)
		for link in resolved:
			var pa := Vector3(link.sprocket_a.position) * micro_cell_size
			var pb := Vector3(link.sprocket_b.position) * micro_cell_size
			var ax := Vector3(PartConfig.get_direction_vector(link.sprocket_a.direction))
			var rad := float(maxi(1, PartData.get_gear_radius(link.sprocket_a.part_type))) * micro_cell_size * 0.85
			container.add_child(ChainMeshBuilder.build_chain_visual(pa, pb, ax, rad, 1.0))

	if "track_links" in graph:
		for pair in graph.track_links:
			if not (pair is Dictionary):
				continue
			var pos_a: Vector3i = pair.get("a", Vector3i.ZERO)
			var pos_b: Vector3i = pair.get("b", Vector3i.ZERO)
			var wa: PartConfig = null
			var wb: PartConfig = null
			for c in configs:
				if PartData.is_wheel(c.part_type):
					if c.position == pos_a: wa = c
					elif c.position == pos_b: wb = c
			if wa != null and wb != null:
				var pa := Vector3(wa.position) * micro_cell_size
				var pb := Vector3(wb.position) * micro_cell_size
				var ax := Vector3(PartConfig.get_direction_vector(wa.direction))
				var rad := PartData.get_wheel_radius(wa.part_type, wa.length_in_voxels)
				container.add_child(ChainMeshBuilder.build_tank_track_visual(pa, pb, ax, rad, 1.0))
