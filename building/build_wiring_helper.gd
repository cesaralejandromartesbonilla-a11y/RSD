## build_wiring_helper.gd
## Visualización 3D y acciones de cableado/tuberías para BuildMode.

class_name BuildWiringHelper
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const InputSystem = preload("res://core/input_system.gd")

static func clear_visuals(wiring_root: Node3D, preview_mesh: MeshInstance3D) -> void:
	if is_instance_valid(wiring_root):
		for child in wiring_root.get_children():
			child.queue_free()
	if is_instance_valid(preview_mesh):
		preview_mesh.visible = false

static func refresh_visuals(
	wiring_root: Node3D,
	preview_mesh: MeshInstance3D,
	graph: Node,
	cell_size: float,
	micro_cell_size: float,
	mats: Dictionary
) -> void:
	if not is_instance_valid(wiring_root) or graph == null:
		return
	clear_visuals(wiring_root, preview_mesh)

	var central: PartConfig = graph.get_central_module()
	if central == null:
		return
	var c_pos: Vector3 = Vector3(central.position) * micro_cell_size

	var marker := MeshInstance3D.new()
	var box_m := BoxMesh.new()
	box_m.size = Vector3.ONE * cell_size * 0.35
	marker.mesh = box_m
	var mat_c := StandardMaterial3D.new()
	mat_c.albedo_color = Color(1.0, 0.85, 0.1)
	mat_c.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = mat_c
	marker.position = c_pos
	wiring_root.add_child(marker)

	var steer_lines: Array[Vector3] = []
	var steer_inv_lines: Array[Vector3] = []
	var throttle_lines: Array[Vector3] = []
	var bus: InputSystem.InputBus = graph.get_input_bus()
	for w in bus.wires:
		var target_pos: Vector3 = Vector3(w.target_pos) * micro_cell_size
		if w.source_id == "steer":
			if w.inverted:
				steer_inv_lines.append(c_pos)
				steer_inv_lines.append(target_pos)
			else:
				steer_lines.append(c_pos)
				steer_lines.append(target_pos)
		elif w.source_id == "throttle":
			throttle_lines.append(c_pos)
			throttle_lines.append(target_pos)

	_add_wire_mesh(wiring_root, steer_lines, mats["wire_steer"], cell_size)
	_add_wire_mesh(wiring_root, steer_inv_lines, mats["wire_steer_inv"], cell_size)
	_add_wire_mesh(wiring_root, throttle_lines, mats["wire_throttle"], cell_size)

static func _add_wire_mesh(wiring_root: Node3D, points: Array[Vector3], mat: Material, cell_size: float) -> void:
	if points.is_empty():
		return
	var imm := ImmediateMesh.new()
	imm.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for pt in points:
		imm.surface_add_vertex(pt)
	imm.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = imm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wiring_root.add_child(mi)

	for i in range(1, points.size(), 2):
		var term := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.10 * cell_size
		sm.height = 0.20 * cell_size
		term.mesh = sm
		term.material_override = mat
		term.position = points[i]
		wiring_root.add_child(term)

static func update_preview(
	preview_mesh: MeshInstance3D,
	graph: Node,
	hovered: PartConfig,
	micro_cell_size: float,
	mat_preview: Material
) -> void:
	if graph == null or not is_instance_valid(preview_mesh):
		return
	var central: PartConfig = graph.get_central_module()
	if central == null or hovered == null or hovered.equals(central):
		preview_mesh.visible = false
		return
	var imm := ImmediateMesh.new()
	imm.surface_begin(Mesh.PRIMITIVE_LINES, mat_preview)
	imm.surface_add_vertex(Vector3(central.position) * micro_cell_size)
	imm.surface_add_vertex(Vector3(hovered.position) * micro_cell_size)
	imm.surface_end()
	preview_mesh.mesh = imm
	preview_mesh.visible = true

static func apply_wiring_action(
	graph: Node,
	hovered: PartConfig,
	is_left: bool,
	is_shift: bool,
	hose_tool,
	on_push_undo: Callable,
	on_refresh_wires: Callable,
	on_refresh_links: Callable,
	on_message: Callable
) -> void:
	if graph == null or hovered == null:
		return
	var bus: InputSystem.InputBus = graph.get_input_bus()

	if is_left and is_shift:
		on_push_undo.call()
		graph.set_central_module(hovered)
		on_refresh_wires.call()
		on_message.call("🕹️ Cabina reasignada a: %s en %s" % [PartData.get_part_name(hovered.part_type), hovered.position])
		return

	if not is_left:
		hose_tool.reset()
		var removed_any := false
		if bus.has_wire_for_port(hovered.position, "steer") or bus.has_wire_for_port(hovered.position, "throttle") or bus.has_wire_for_port(hovered.position, "brake"):
			on_push_undo.call()
			bus.remove_wires_for_target(hovered.position)
			on_refresh_wires.call()
			removed_any = true
		if graph.has_method("remove_chain_links_at"):
			graph.call("remove_chain_links_at", hovered.position)
			on_refresh_links.call()
			removed_any = true
		if removed_any:
			on_message.call("✂️ Cables/tuberías desconectados de: %s" % PartData.get_part_name(hovered.part_type))
		return

	if PartData.is_wheel(hovered.part_type):
		on_push_undo.call()
		var existing: InputSystem.InputWire = bus.get_wire_for_port(hovered.position, "steer")
		if existing == null:
			bus.add_wire(InputSystem.InputWire.new("steer", hovered.position, "steer", false, 1.0))
			on_message.call("🟢 Dirección Normal [A/D] asignada a rueda")
		elif not existing.inverted:
			existing.inverted = true
			bus.is_customized = true
			on_message.call("🟠 Dirección Invertida (4WS) asignada a rueda")
		else:
			bus.remove_wire(hovered.position, "steer")
			on_message.call("⚪ Rueda desacoplada de dirección (Eje fijo)")
		on_refresh_wires.call()
		return

	if PartData.is_motor(hovered.part_type):
		on_push_undo.call()
		if bus.get_wire_for_port(hovered.position, "throttle") == null:
			bus.add_wire(InputSystem.InputWire.new("throttle", hovered.position, "throttle", false, 1.0))
			on_message.call("🔵 Acelerador [W/S] conectado al motor")
		else:
			bus.remove_wire(hovered.position, "throttle")
			on_message.call("⚪ Acelerador desconectado del motor")
		on_refresh_wires.call()
		return

	if PartData.is_brake(hovered.part_type):
		on_push_undo.call()
		if bus.get_wire_for_port(hovered.position, "brake") == null:
			bus.add_wire(InputSystem.InputWire.new("brake", hovered.position, "brake", false, 1.0))
			on_message.call("🛑 Freno [Espacio] conectado")
		else:
			bus.remove_wire(hovered.position, "brake")
			on_message.call("⚪ Freno desconectado")
		on_refresh_wires.call()
		return

	if hose_tool._pick_aux_port(hovered, graph) != null:
		var h_res: Dictionary = hose_tool.handle_part_click(graph, hovered)
		on_message.call(str(h_res.get("message", "")))
		on_refresh_links.call()
		return

	on_message.call("ℹ️ Bloque: %s [Shift+Clic para designar Cabina]" % PartData.get_part_name(hovered.part_type))
