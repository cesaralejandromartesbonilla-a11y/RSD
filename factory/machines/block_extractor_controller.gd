class_name BlockExtractorController
extends Node3D

## Controlador en tiempo de ejecución para el bloque Extractor Minero en vehículos/factorías (RSD)
signal ore_extracted(item: PickableItem)

@export var extraction_interval: float = 2.5
@export var is_active: bool = true
@export var eject_speed: float = 2.0
@export var vein_search_radius: float = 4.5
@export var require_mineral_vein: bool = false

var visual_node: Node3D = null
var rotator_node: Node3D = null
var spawn_marker: Marker3D = null
var resource_data: ItemData = null
var active_vein: StaticBody3D = null

var _timer: float = 0.0

func _ready() -> void:
	if resource_data == null:
		resource_data = ItemData.new()
		resource_data.id = &"iron_ore"
		resource_data.item_name = "Mena de Hierro"
		resource_data.item_category = "raw"
		resource_data.mass = 1.2
		resource_data.base_value = 10
		resource_data.mesh_color = Color(0.55, 0.35, 0.20)

	_find_visual_elements()

func setup(p_visual: Node3D, _p_cell_size: float = 0.5) -> void:
	visual_node = p_visual
	if resource_data == null:
		_ready()
	else:
		_find_visual_elements()

func _find_visual_elements() -> void:
	if visual_node != null:
		rotator_node = visual_node.get_node_or_null("Rotator")
		spawn_marker = visual_node.get_node_or_null("SpawnMarker")

func _physics_process(delta: float) -> void:
	if not is_active:
		return

	# Animación continua de rotación de la broca perforadora
	if rotator_node != null:
		rotator_node.rotate_z(12.0 * delta)

	_timer += delta
	if _timer >= extraction_interval:
		_timer = 0.0
		extract_ore()

## Busca la veta mineral más cercana en grupo "mineral_vein" dentro de vein_search_radius.
func find_nearest_mineral_vein() -> StaticBody3D:
	if not is_inside_tree() or get_tree() == null:
		return null
	var veins := get_tree().get_nodes_in_group("mineral_vein")
	var best: StaticBody3D = null
	var best_dist := vein_search_radius
	var my_pos := global_position
	for v in veins:
		if v is StaticBody3D and is_instance_valid(v) and v.is_inside_tree():
			var yield_left: int = int(v.get_meta("yield_remaining", 50))
			if yield_left <= 0:
				continue
			var d := my_pos.distance_to(v.global_position)
			if d <= best_dist:
				best_dist = d
				best = v as StaticBody3D
	return best

func extract_ore() -> PickableItem:
	active_vein = find_nearest_mineral_vein()
	if active_vein != null:
		var res_id: StringName = StringName(active_vein.get_meta("resource_id", &"iron_ore"))
		resource_data = FactoryItemRegistry.get_item(res_id)
		var rem: int = maxi(0, int(active_vein.get_meta("yield_remaining", 50)) - 1)
		active_vein.set_meta("yield_remaining", rem)
		if rem <= 0:
			active_vein.visible = false
	elif require_mineral_vein:
		return null

	var item = PickableItem.new()
	item.data = resource_data

	var root = get_tree().current_scene if (is_inside_tree() and get_tree()) else null
	if root:
		root.add_child(item)
	elif get_parent():
		get_parent().add_child(item)

	# Ubicación de salida (tobera / chute trasero-superior)
	var spawn_pos: Vector3 = Vector3.ZERO
	if spawn_marker != null and spawn_marker.is_inside_tree():
		spawn_pos = spawn_marker.global_position
	elif visual_node != null and visual_node.is_inside_tree():
		spawn_pos = visual_node.global_position + visual_node.global_transform.basis * Vector3(0.0, 0.25, -0.22)
	elif is_inside_tree():
		spawn_pos = global_position + Vector3(0.0, 0.25, -0.22)

	if item.is_inside_tree():
		item.global_position = spawn_pos
	else:
		item.position = spawn_pos

	# Dirección de eyección parabólica: hacia arriba y hacia atrás respecto a la punta
	var basis_to_use: Basis = visual_node.global_transform.basis if (visual_node and visual_node.is_inside_tree()) else (global_transform.basis if is_inside_tree() else Basis.IDENTITY)
	var eject_dir: Vector3 = basis_to_use * Vector3(0.0, 0.85, -1.1).normalized()
	var impulse: Vector3 = eject_dir * (eject_speed * item.mass)
	item.linear_velocity = impulse / max(0.01, item.mass)
	item.apply_central_impulse(impulse)

	ore_extracted.emit(item)
	return item
