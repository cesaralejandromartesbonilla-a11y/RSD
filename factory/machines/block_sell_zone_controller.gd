class_name BlockSellZoneController
extends SellZone

## Controlador en tiempo de ejecución para el bloque Terminal de Venta en vehículos/factorías (RSD)
var visual_node: Node3D = null
var cell_size: float = 0.5

func setup(p_visual: Node3D, p_cell_size: float = 0.5) -> void:
	visual_node = p_visual
	cell_size = p_cell_size
	_ready()
	_configure_trigger_area()

func _configure_trigger_area() -> void:
	var col = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col != null:
		var box := BoxShape3D.new()
		box.size = Vector3(cell_size * 0.85, cell_size * 0.45, cell_size * 0.85)
		col.shape = box
		col.position = Vector3(0.0, cell_size * 0.20, 0.0)

	if absorb_marker == null:
		absorb_marker = Marker3D.new()
		absorb_marker.name = "AbsorbMarker"
		absorb_marker.position = Vector3(0.0, 0.0, 0.0)
		add_child(absorb_marker)
