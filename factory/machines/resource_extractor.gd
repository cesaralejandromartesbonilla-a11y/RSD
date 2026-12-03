class_name ResourceExtractor
extends Node3D

## Extractor de terreno / Yacimiento que instancia fragmentos minerales físicos periódicamente (RSD)
signal resource_spawned(item: PickableItem)

@export var resource_data: ItemData
@export var extraction_interval: float = 3.0
@export var is_active: bool = true
@export var eject_impulse: Vector3 = Vector3(0.0, 0.4, 1.2)
@export var spawn_marker: Marker3D

var _timer: float = 0.0

func _ready() -> void:
	if spawn_marker == null:
		spawn_marker = get_node_or_null("SpawnMarker")
		if spawn_marker == null:
			spawn_marker = Marker3D.new()
			spawn_marker.position = Vector3(0, 0.5, 0.5)
			add_child(spawn_marker)

func _physics_process(delta: float) -> void:
	if not is_active or resource_data == null:
		return

	_timer += delta
	if _timer >= extraction_interval:
		_timer = 0.0
		spawn_resource()

func spawn_resource() -> PickableItem:
	if resource_data == null:
		return null

	var item = PickableItem.new()
	item.data = resource_data

	var root = get_tree().current_scene if (is_inside_tree() and get_tree()) else null
	if root:
		root.add_child(item)
	elif get_parent():
		get_parent().add_child(item)

	var spawn_pos = Vector3(0, 0.5, 0.5)
	if spawn_marker != null and spawn_marker.is_inside_tree():
		spawn_pos = spawn_marker.global_position
	elif is_inside_tree():
		spawn_pos = global_position + Vector3(0, 0.5, 0.5)

	if item.is_inside_tree():
		item.global_position = spawn_pos
	else:
		item.position = spawn_pos

	# Impulso físico hacia adelante/cinta
	var basis_to_use = global_transform.basis if is_inside_tree() else transform.basis
	var world_impulse = basis_to_use * eject_impulse
	item.apply_central_impulse(world_impulse)

	resource_spawned.emit(item)
	return item
