class_name FurnaceMachine
extends Node3D

## Horno industrial de fundición térmica (RSD)
## Recibe mena cruda mediante PhysicalDropZone y expulsa lingotes refinados físicamente.
signal ingot_produced(item: PickableItem)

@export var input_recipe: RecipeData
@export var eject_impulse: Vector3 = Vector3(0.0, 0.3, 1.5)

var inventory: InventoryComponent = null
var drop_zone: PhysicalDropZone = null
var burner: BurnerComponent = null
var processor: ProcessorComponent = null
var eject_marker: Marker3D = null

func _ready() -> void:
	_ensure_components()
	if processor and input_recipe:
		processor.recipes = [input_recipe]
		if not processor.request_spawn_drop.is_connected(_on_request_spawn_drop):
			processor.request_spawn_drop.connect(_on_request_spawn_drop)

func _ensure_components() -> void:
	if inventory == null:
		inventory = get_node_or_null("InventoryComponent") as InventoryComponent
	if inventory == null:
		inventory = InventoryComponent.new()
		inventory.name = "InventoryComponent"
		inventory.max_capacity = 6
		add_child(inventory)

	if burner == null:
		burner = get_node_or_null("BurnerComponent") as BurnerComponent
	if burner == null:
		burner = BurnerComponent.new()
		burner.name = "BurnerComponent"
		burner.is_always_burning = true # Encendido continuo para MVP
		add_child(burner)

	if processor == null:
		processor = get_node_or_null("ProcessorComponent") as ProcessorComponent
	if processor == null:
		processor = ProcessorComponent.new()
		processor.name = "ProcessorComponent"
		processor.input_inv = inventory
		processor.burner = burner
		processor.fuel_mode = ProcessorComponent.FuelMode.NONE
		add_child(processor)

	if drop_zone == null:
		drop_zone = get_node_or_null("PhysicalDropZone") as PhysicalDropZone
	if drop_zone == null:
		drop_zone = PhysicalDropZone.new()
		drop_zone.name = "PhysicalDropZone"
		drop_zone.target_inventory = inventory
		add_child(drop_zone)

		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(0.8, 0.8, 0.8)
		col.shape = box
		col.position = Vector3(0, 0.6, -0.4)
		drop_zone.add_child(col)

	if eject_marker == null:
		eject_marker = get_node_or_null("EjectMarker") as Marker3D
	if eject_marker == null:
		eject_marker = Marker3D.new()
		eject_marker.name = "EjectMarker"
		eject_marker.position = Vector3(0, 0.4, 0.8)
		add_child(eject_marker)

func _on_request_spawn_drop(item_data: ItemData, count: int) -> void:
	for i in range(count):
		var spawned = PickableItem.new()
		spawned.data = item_data

		var scn = get_tree().current_scene if (is_inside_tree() and get_tree()) else null
		if scn:
			scn.add_child(spawned)
		elif get_parent():
			get_parent().add_child(spawned)

		var spawn_pos = Vector3(0, 0.4, 0.8)
		if eject_marker != null and eject_marker.is_inside_tree():
			spawn_pos = eject_marker.global_position
		elif is_inside_tree():
			spawn_pos = global_position + Vector3(0, 0.4, 0.8)

		if spawned.is_inside_tree():
			spawned.global_position = spawn_pos
		else:
			spawned.position = spawn_pos

		var basis_to_use = global_transform.basis if is_inside_tree() else transform.basis
		var impulse = basis_to_use * eject_impulse
		spawned.apply_central_impulse(impulse)
		ingot_produced.emit(spawned)
