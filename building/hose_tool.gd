## hose_tool.gd
## Herramienta de taller desacoplada para conectar puertos compatibles mediante mangueras
## flexibles (FLUID_FUEL, FLUID_AIR, FLUID_HYDRAULIC, ITEM_DUCT) con código de color.

class_name HoseTool
extends RefCounted

const PartPortSpec = preload("res://core/part_port_spec.gd")
const HoseMeshBuilder = preload("res://core/meshes/hose_mesh_builder.gd")

var pending_pos: Vector3i = Vector3i(999999, 999999, 999999)
var pending_port_id: String = ""
var pending_port_type: int = -1
var has_pending: bool = false

func reset() -> void:
	has_pending = false
	pending_port_id = ""
	pending_port_type = -1
	pending_pos = Vector3i(999999, 999999, 999999)

func _pick_aux_port(cfg: PartConfig, graph: Node = null) -> PartPortSpec.PortDef:
	if cfg == null:
		return null
	if cfg.part_type == 375 and graph != null and graph.has_method("get_part_settings"):
		var pset: Dictionary = graph.call("get_part_settings", cfg.position)
		if str(pset.get("fluid_type", "water")) == "fuel":
			return PartPortSpec.PortDef.new("fuel_out", PartPortSpec.PortType.FLUID_FUEL, Vector3(-0.23, 0.0, 0.0), Vector3.LEFT, true)
	for p in PartPortSpec.get_ports_for_part(cfg.part_type):
		if p.port_type != PartPortSpec.PortType.AXIS:
			return p
	return null

func handle_part_click(graph: Node, cfg: PartConfig) -> Dictionary:
	if graph == null or cfg == null:
		reset()
		return { "ok": false, "message": "💧 Selecciona una pieza con puerto de fluido o ducto" }

	var port := _pick_aux_port(cfg, graph)
	if port == null:
		reset()
		return { "ok": false, "message": "⚠️ Esta pieza no tiene puertos de manguera/ducto" }

	if not has_pending:
		pending_pos = cfg.position
		pending_port_id = port.port_id
		pending_port_type = port.port_type
		has_pending = true
		return {
			"ok": true,
			"message": "💧 Puerto %s seleccionado; elige el destino compatible" % PartPortSpec.get_port_label(port.port_type)
		}

	if cfg.position == pending_pos:
		reset()
		return { "ok": false, "message": "Conexión de manguera cancelada" }

	if not PartPortSpec.are_ports_compatible(pending_port_type, port.port_type):
		reset()
		return { "ok": false, "message": "⚠️ Puertos incompatibles (colores distintos)" }

	var start_pos: Vector3i = pending_pos
	var start_id: String = pending_port_id
	var ptype: int = pending_port_type
	reset()

	var ok: bool = bool(graph.call("add_hose_link", start_pos, start_id, cfg.position, port.port_id, ptype))
	return {
		"ok": ok,
		"message": "💧 Manguera %s conectada" % PartPortSpec.get_port_label(ptype) if ok else "No se pudo conectar la manguera"
	}

static func rebuild_hose_previews(container: Node3D, graph: Node, micro_cell_size: float) -> void:
	if container == null or graph == null or not ("hose_links" in graph):
		return
	for ch in container.get_children():
		ch.queue_free()
	var cell_size: float = micro_cell_size * 3.0
	for h in graph.hose_links:
		if not (h is Dictionary):
			continue
		var pa: Vector3i = h.get("a", Vector3i.ZERO)
		var pb: Vector3i = h.get("b", Vector3i.ZERO)
		var ptype: int = int(h.get("port_type", PartPortSpec.PortType.FLUID_FUEL))
		var wa: Vector3 = Vector3(pa) * micro_cell_size + Vector3(-cell_size * 0.45, 0.0, 0.0)
		var wb: Vector3 = Vector3(pb) * micro_cell_size + Vector3(cell_size * 0.45, 0.0, 0.0)
		container.add_child(HoseMeshBuilder.build_hose_visual(wa, Vector3.LEFT, wb, Vector3.RIGHT, ptype))
