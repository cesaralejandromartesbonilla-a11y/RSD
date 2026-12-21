## build_part_node_factory.gd
## Construye el nodo visual y el colisionador StaticBody3D de cada pieza en BuildMode.

class_name BuildPartNodeFactory
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")

static func create_placed_part_node(config: PartConfig, cell_size: float, micro_cell_size: float) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(config.position) * micro_cell_size
	root.add_child(PartMeshFactory.create_visual_node(config, cell_size))

	var body := StaticBody3D.new()
	var csh := CollisionShape3D.new()
	if PartData.is_axle(config.part_type):
		var cyl := CylinderShape3D.new()
		cyl.height = float(config.length_in_voxels if config.length_in_voxels > 0 else 3) * micro_cell_size * 0.98
		cyl.radius = micro_cell_size * 0.85
		csh.shape = cyl
		PartMeshFactory._apply_direction_orientation(body, config.direction)
	elif PartData.is_gear(config.part_type):
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(micro_cell_size, float(PartData.get_gear_radius(config.part_type)) * micro_cell_size)
		cyl.height = micro_cell_size * 0.95
		csh.shape = cyl
		PartMeshFactory._apply_direction_orientation(body, config.direction)
	elif PartData.is_wheel(config.part_type):
		var cyl := CylinderShape3D.new()
		cyl.radius = PartData.get_wheel_radius(config.part_type, config.length_in_voxels)
		cyl.height = cell_size * 0.85
		csh.shape = cyl
		PartMeshFactory._apply_direction_orientation(body, config.direction)
	elif PartData.is_structure(config.part_type):
		var box := BoxShape3D.new()
		var len_v: float = float(config.length_in_voxels if config.length_in_voxels > 0 else 3) / 3.0
		box.size = Vector3(cell_size * 0.95, cell_size * len_v * 0.95, cell_size * 0.95)
		csh.shape = box
		PartMeshFactory._apply_part_basis(body, config.direction, config.rotation)
	elif PartData.is_aero_surface(config.part_type):
		var box := BoxShape3D.new()
		var s: float = micro_cell_size
		match config.part_type:
			351:
				box.size = Vector3(s * 0.95, s * 0.25, s * 1.95)
				csh.position = Vector3(0.0, 0.0, s * 0.5)
			352:
				box.size = Vector3(s * 1.95, s * 0.25, s * 1.95)
				csh.position = Vector3(s * 0.5, 0.0, s * 0.5)
			_:
				box.size = Vector3(s * 0.95, s * 0.25, s * 0.95)
		csh.shape = box
		PartMeshFactory._apply_part_basis(body, config.direction, config.rotation)
	else:
		var box := BoxShape3D.new()
		box.size = Vector3.ONE * cell_size * 0.95
		csh.shape = box
	body.add_child(csh)
	body.set_meta("part_config", config)
	root.add_child(body)
	return root
