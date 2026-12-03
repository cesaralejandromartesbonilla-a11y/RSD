class_name BlockStorageHopperController
extends StorageHopper

## Controlador en tiempo de ejecución para el bloque Tolva de Almacén en vehículos/factorías (RSD)
var visual_node: Node3D = null
var cell_size: float = 0.5

func setup(p_visual: Node3D, p_cell_size: float = 0.5) -> void:
	visual_node = p_visual
	cell_size = p_cell_size
	max_capacity = 32
	_ready()
	_configure_zones()

func _configure_zones() -> void:
	if drop_zone != null:
		drop_zone.position = Vector3(0.0, cell_size * 0.35, 0.0)
		var col = drop_zone.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if col != null:
			var box := BoxShape3D.new()
			box.size = Vector3(cell_size * 0.85, cell_size * 0.45, cell_size * 0.85)
			col.shape = box

	if eject_marker != null:
		eject_marker.position = Vector3(0.0, -cell_size * 0.15, cell_size * 0.45)
