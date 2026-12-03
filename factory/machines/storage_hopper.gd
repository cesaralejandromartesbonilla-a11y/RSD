class_name StorageHopper
extends Node3D

## Tolva de almacenamiento masivo y buffer de inventario (RSD)
signal stock_changed(total_count: int)

@export var max_capacity: int = 64

var inventory: InventoryComponent = null
var drop_zone: PhysicalDropZone = null
var eject_marker: Marker3D = null

func _ready() -> void:
	_ensure_components()

func _ensure_components() -> void:
	if inventory == null:
		inventory = get_node_or_null("InventoryComponent") as InventoryComponent
	if inventory == null:
		inventory = InventoryComponent.new()
		inventory.name = "InventoryComponent"
		inventory.max_capacity = max_capacity
		add_child(inventory)
		inventory.inventory_changed.connect(func(): stock_changed.emit(inventory.stored_items.size()))

	if drop_zone == null:
		drop_zone = get_node_or_null("PhysicalDropZone") as PhysicalDropZone
	if drop_zone == null:
		drop_zone = PhysicalDropZone.new()
		drop_zone.name = "PhysicalDropZone"
		drop_zone.target_inventory = inventory
		add_child(drop_zone)

		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(1.0, 1.0, 1.0)
		col.shape = box
		col.position = Vector3(0, 0.8, 0)
		drop_zone.add_child(col)

	if eject_marker == null:
		eject_marker = get_node_or_null("EjectMarker") as Marker3D
	if eject_marker == null:
		eject_marker = Marker3D.new()
		eject_marker.name = "EjectMarker"
		eject_marker.position = Vector3(0, 0.2, 0.8)
		add_child(eject_marker)

func dispense_item(item_name: String = "") -> PickableItem:
	if inventory == null or inventory.is_empty():
		return null

	var item_data: ItemData = null
	if item_name.is_empty():
		item_data = inventory.stored_items[0]
		inventory.remove_item(item_data)
	else:
		item_data = inventory.extract_item_by_name(item_name)

	if item_data == null:
		return null

	var spawned = PickableItem.new()
	spawned.data = item_data
	var scn = get_tree().current_scene if (is_inside_tree() and get_tree()) else null
	if scn:
		scn.add_child(spawned)
	elif get_parent():
		get_parent().add_child(spawned)

	var spawn_pos = Vector3(0, 0.2, 0.8)
	if eject_marker != null and eject_marker.is_inside_tree():
		spawn_pos = eject_marker.global_position
	elif is_inside_tree():
		spawn_pos = global_position + Vector3(0, 0.2, 0.8)

	if spawned.is_inside_tree():
		spawned.global_position = spawn_pos
	else:
		spawned.position = spawn_pos

	var basis_to_use = global_transform.basis if is_inside_tree() else transform.basis
	spawned.apply_central_impulse(basis_to_use * Vector3(0, 0.2, 1.0))
	return spawned
