class_name PhysicalDropZone
extends Area3D

## Tolva / Embudo receptor que detecta PickableItem y los deposita en un InventoryComponent (RSD)
signal item_absorbed(item)
signal item_rejected(item)

@export var target_inventory: InventoryComponent
@export var absorb_marker: Marker3D
@export var allowed_names: Array[String] = []

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if body == null:
		return

	var is_pickable = (body is PickableItem) or body.is_in_group("pickable_items") or (body.get("data") != null)
	if not is_pickable:
		return

	var item_data = body.get("data")
	if item_data == null:
		return

	var is_absorbed = bool(body.get("is_being_absorbed"))
	if is_absorbed:
		return

	# Filtro opcional por nombre específico
	if not allowed_names.is_empty() and not allowed_names.has(item_data.item_name):
		item_rejected.emit(item_data)
		return

	if target_inventory != null:
		if not target_inventory.can_accept(item_data):
			item_rejected.emit(item_data)
			return
		target_inventory.add_item(item_data)
		item_absorbed.emit(item_data)

		var target_pos = Vector3.ZERO
		if absorb_marker != null and absorb_marker.is_inside_tree():
			target_pos = absorb_marker.global_position
		elif is_inside_tree():
			target_pos = global_position

		if body.has_method("smooth_absorb_to"):
			body.smooth_absorb_to(target_pos, 0.22)
		else:
			body.queue_free()
	else:
		item_rejected.emit(item_data)
