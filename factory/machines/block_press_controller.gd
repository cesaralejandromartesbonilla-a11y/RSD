class_name BlockPressController
extends PressMachine

const FactoryItemRegistry = preload("res://factory/resources/factory_item_registry.gd")

## Controlador en tiempo de ejecución para el bloque Prensa Mecánica en vehículos/factorías (RSD)
var visual_node: Node3D = null
var cell_size: float = 0.5
var piston_node: Node3D = null
var input_conveyor: BlockConveyorController = null
var output_conveyor: BlockConveyorController = null

func _ready() -> void:
	if combination_recipe == null:
		combination_recipe = FactoryItemRegistry.get_recipe(&"press_plate")
	super._ready()
	_find_piston()

func setup(p_visual: Node3D, p_cell_size: float = 0.5) -> void:
	visual_node = p_visual
	cell_size = p_cell_size
	if combination_recipe == null:
		combination_recipe = FactoryItemRegistry.get_recipe(&"press_plate")
	_ready()
	_configure_zones()
	_find_piston()
	update_connected_conveyors()

func _find_piston() -> void:
	if visual_node != null:
		piston_node = visual_node.get_node_or_null("Piston")

func _configure_zones() -> void:
	if drop_zone != null:
		# Entrada a ras de cinta transportadora (cota Y ~ 0.0) con rango amplio de captura desde la cinta de entrada
		drop_zone.position = Vector3(0.0, 0.10 * cell_size, -cell_size * 0.25)
		var col = drop_zone.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if col != null:
			var box = BoxShape3D.new()
			box.size = Vector3(cell_size * 0.75, cell_size * 0.45, cell_size * 0.65)
			col.shape = box

	if eject_marker != null:
		# Salida frontal rasante sobre la cinta
		eject_marker.position = Vector3(0.0, 0.06 * cell_size, cell_size * 0.46)

## Detecta automáticamente cintas transportadoras contiguas de entrada (-Z) y salida (+Z)
func update_connected_conveyors() -> void:
	input_conveyor = _find_adjacent_conveyor(false)
	output_conveyor = _find_adjacent_conveyor(true)

func _find_adjacent_conveyor(is_output: bool) -> BlockConveyorController:
	var basis_to_use: Basis = visual_node.global_transform.basis if (visual_node and visual_node.is_inside_tree()) else (global_transform.basis if is_inside_tree() else (visual_node.transform.basis if visual_node != null else transform.basis))
	var my_origin: Vector3 = visual_node.global_position if (visual_node and visual_node.is_inside_tree()) else (global_position if is_inside_tree() else (visual_node.position if visual_node != null else position))
	var target_dir: Vector3 = basis_to_use.z.normalized() * (1.0 if is_output else -1.0)
	var expected_pos: Vector3 = my_origin + target_dir * cell_size

	# 1. Búsqueda entre hermanos de chasis / contenedor padre
	var p = get_parent()
	if p != null:
		for child in p.get_children():
			if child is BlockConveyorController and is_instance_valid(child):
				var c_ctrl := child as BlockConveyorController
				var c_pos = c_ctrl._get_center_pos()
				if c_pos.distance_to(expected_pos) < cell_size * 0.65:
					return c_ctrl

	# 2. Búsqueda en el grupo global "conveyors"
	if is_inside_tree() and get_tree() != null:
		var conveyors = get_tree().get_nodes_in_group("conveyors")
		for conv in conveyors:
			if conv is BlockConveyorController and conv.is_inside_tree() and is_instance_valid(conv):
				if conv.global_position.distance_to(expected_pos) < cell_size * 0.65:
					return conv as BlockConveyorController

	return null

func _trigger_piston_animation() -> void:
	if piston_node == null:
		return
	# Animación de golpe de compresión: desciende desde su soporte alto hasta la bancada rasante y retorna
	var start_y: float = cell_size * 0.70
	var pressed_y: float = cell_size * 0.08
	var tw = create_tween()
	tw.tween_property(piston_node, "position:y", pressed_y, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(piston_node, "position:y", start_y, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_request_spawn_drop(item_data: ItemData, count: int) -> void:
	_trigger_piston_animation()
	update_connected_conveyors()

	for i in range(count):
		var spawned = PickableItem.new()
		spawned.data = item_data

		var scn = get_tree().current_scene if (is_inside_tree() and get_tree()) else null
		if scn == null and is_inside_tree() and get_tree() != null and get_tree().root != null:
			scn = get_tree().root
		if scn:
			scn.add_child(spawned)
		elif get_parent():
			get_parent().add_child(spawned)

		var basis_to_use: Basis = visual_node.global_transform.basis if (visual_node and visual_node.is_inside_tree()) else (global_transform.basis if is_inside_tree() else Basis.IDENTITY)
		var base_origin: Vector3 = visual_node.global_position if (visual_node and visual_node.is_inside_tree()) else (global_position if is_inside_tree() else Vector3.ZERO)

		if output_conveyor != null and is_instance_valid(output_conveyor):
			_spawn_directly_on_conveyor(spawned, output_conveyor)
		else:
			_spawn_standard_ejection(spawned, basis_to_use, base_origin)

		plate_produced.emit(spawned)

## Genera el ítem directamente sobre la cinta de salida, centrado y con velocidad sincronizada
func _spawn_directly_on_conveyor(spawned: PickableItem, conv: BlockConveyorController) -> void:
	var conv_basis: Basis = conv._get_basis()
	var conv_pos: Vector3 = conv._get_center_pos()
	var belt_up: Vector3 = conv_basis.y.normalized()
	var belt_fwd: Vector3 = conv_basis.z.normalized()

	# Colocar sobre la superficie rodante centrado transversalmente (X=0) y al inicio del tramo
	var spawn_pos: Vector3 = conv_pos + belt_up * (0.04 * 0.52) - belt_fwd * (cell_size * 0.20)
	if spawned.is_inside_tree():
		spawned.global_position = spawn_pos
	else:
		spawned.position = spawn_pos

	spawned.scale = Vector3.ONE * 0.52
	spawned.linear_velocity = belt_fwd * conv.belt_speed
	spawned.angular_velocity = Vector3.ZERO
	conv._on_body_entered(spawned)

## Eyección estándar balística por la boca frontal si no hay cinta conectada
func _spawn_standard_ejection(spawned: PickableItem, basis_to_use: Basis, base_origin: Vector3) -> void:
	var local_offset: Vector3 = eject_marker.position if eject_marker != null else Vector3(0.0, 0.06 * cell_size, cell_size * 0.46)
	var spawn_pos: Vector3 = base_origin + basis_to_use * local_offset
	if spawned.is_inside_tree():
		spawned.global_position = spawn_pos
	else:
		spawned.position = spawn_pos

	var eject_dir: Vector3 = basis_to_use * Vector3(0.0, 0.05, 1.2).normalized()
	var impulse: Vector3 = eject_dir * (2.0 * spawned.mass)
	spawned.linear_velocity = impulse / max(0.01, spawned.mass)
	spawned.apply_central_impulse(impulse)
