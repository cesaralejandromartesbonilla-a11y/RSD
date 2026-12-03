class_name InventoryComponent
extends Node

## Componente modular de inventario para máquinas y almacenes (RSD)
signal inventory_changed
signal item_added(item: ItemData)
signal item_removed(item: ItemData)

@export_group("Capacidad y Filtros")
@export var max_capacity: int = 8
@export var allowed_categories: Array = []

@export_group("Reglas de Interacción")
@export var player_can_insert: bool = true
@export var player_can_extract: bool = true

var stored_items: Array[ItemData] = []

func can_accept(item: ItemData) -> bool:
	if item == null:
		return false
	if stored_items.size() >= max_capacity:
		return false
	if allowed_categories.is_empty():
		return true
	return allowed_categories.has(item.item_category)

func add_item(item: ItemData) -> bool:
	if can_accept(item):
		stored_items.append(item)
		item_added.emit(item)
		inventory_changed.emit()
		return true
	return false

func remove_item(item: ItemData) -> bool:
	if stored_items.has(item):
		stored_items.erase(item)
		item_removed.emit(item)
		inventory_changed.emit()
		return true
	return false

func extract_item_by_name(target_id_or_name: Variant) -> ItemData:
	var target_str := str(target_id_or_name)
	for i in range(stored_items.size()):
		if stored_items[i] != null and (stored_items[i].item_name == target_str or str(stored_items[i].id) == target_str):
			var found = stored_items[i]
			stored_items.remove_at(i)
			item_removed.emit(found)
			inventory_changed.emit()
			return found
	return null

func get_item_count(target_id_or_name: Variant) -> int:
	var target_str := str(target_id_or_name)
	var count = 0
	for item in stored_items:
		if item != null and (item.item_name == target_str or str(item.id) == target_str):
			count += 1
	return count

func is_full() -> bool:
	return stored_items.size() >= max_capacity

func is_empty() -> bool:
	return stored_items.is_empty()

func clear_inventory() -> void:
	stored_items.clear()
	inventory_changed.emit()
