class_name SellZone
extends Area3D

## Terminal de liquidación económica (RSD)
## Absorbe ítems físicos y otorga créditos económicos según ItemData.base_value.
signal item_sold(item_data, credits_earned: int, total_credits: int)

@export var total_credits: int = 0
@export var absorb_marker: Marker3D

func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if get_node_or_null("CollisionShape3D") == null:
		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(1.2, 0.8, 1.2)
		col.shape = box
		add_child(col)

func _on_body_entered(body: Node3D) -> void:
	if body == null:
		return
	var is_pickable = (body is PickableItem) or body.is_in_group("pickable_items") or (body.get("data") != null)
	if not is_pickable:
		return

	if bool(body.get("is_being_absorbed")) or body.get("data") == null:
		return

	var item_data = body.get("data")
	var value = int(item_data.get("base_value")) if item_data.get("base_value") != null else 10
	total_credits += value
	item_sold.emit(item_data, value, total_credits)

	var target_pos = Vector3.ZERO
	if absorb_marker != null and absorb_marker.is_inside_tree():
		target_pos = absorb_marker.global_position
	elif is_inside_tree():
		target_pos = global_position

	if body.has_method("smooth_absorb_to"):
		body.smooth_absorb_to(target_pos, 0.2)
	else:
		body.queue_free()
