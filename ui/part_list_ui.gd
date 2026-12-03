## part_list_ui.gd
## Panel de selección de piezas en el modo construcción.
## Genera botones dinámicamente desde el PartRegistry.

class_name PartListUI
extends VBoxContainer

@onready var _build_mode: BuildMode = get_tree().get_first_node_in_group("build_mode")

func _ready() -> void:
	_build_mode = get_tree().get_first_node_in_group("build_mode")
	_populate()

func _populate() -> void:
	for child in get_children():
		child.queue_free()

	var parts := PartRegistry.get_all_unlocked()
	for entry in parts:
		var btn := Button.new()
		btn.text = entry.display_name
		btn.pressed.connect(_on_part_selected.bind(entry.part_type))
		btn.toggle_mode = true
		add_child(btn)

func _on_part_selected(part_type: int) -> void:
	if _build_mode:
		_build_mode.select_part_type(part_type)
	# Deseleccionar otros botones
	for child in get_children():
		if child is Button:
			child.button_pressed = false
	# Marcar el presionado
	var idx := 0
	var parts := PartRegistry.get_all_unlocked()
	for i in parts.size():
		if parts[i].part_type == part_type:
			idx = i
			break
	if idx < get_child_count():
		(get_child(idx) as Button).button_pressed = true
