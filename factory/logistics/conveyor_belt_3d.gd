class_name ConveyorBelt3D
extends StaticBody3D

## Cinta transportadora física para transporte de ítems con constant_linear_velocity (RSD)
@export var belt_speed: float = 2.0
@export var length: float = 2.0
@export var width: float = 0.8
@export var height: float = 0.2
@export var create_procedural_mesh: bool = true

func _ready() -> void:
	# Dirección de empuje físico en el eje local +Z
	var fwd = global_transform.basis.z if is_inside_tree() else transform.basis.z
	constant_linear_velocity = fwd * belt_speed

	if create_procedural_mesh and get_node_or_null("CollisionShape3D") == null:
		_setup_procedural_belt()

func update_speed(new_speed: float) -> void:
	belt_speed = new_speed
	var fwd = global_transform.basis.z if is_inside_tree() else transform.basis.z
	constant_linear_velocity = fwd * belt_speed

func _setup_procedural_belt() -> void:
	# 1. Colisionador de la superficie principal
	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(width, height, length)
	col.shape = box
	col.position = Vector3(0, height * 0.5, 0)
	add_child(col)

	# 2. Malla visual de la superficie
	var mesh_inst = MeshInstance3D.new()
	var b_mesh = BoxMesh.new()
	b_mesh.size = Vector3(width, height, length)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.20, 0.22)
	mat.roughness = 0.8
	b_mesh.material = mat
	mesh_inst.mesh = b_mesh
	mesh_inst.position = col.position
	add_child(mesh_inst)

	# 3. Barandillas laterales (guías) para prevenir caídas de ítems
	_create_rail(Vector3(-width * 0.5 - 0.05, height + 0.1, 0), Vector3(0.08, 0.25, length))
	_create_rail(Vector3(width * 0.5 + 0.05, height + 0.1, 0), Vector3(0.08, 0.25, length))

func _create_rail(pos: Vector3, size: Vector3) -> void:
	var r_col = CollisionShape3D.new()
	var r_box = BoxShape3D.new()
	r_box.size = size
	r_col.shape = r_box
	r_col.position = pos
	add_child(r_col)

	var r_mesh_inst = MeshInstance3D.new()
	var r_mesh = BoxMesh.new()
	r_mesh.size = size
	var r_mat = StandardMaterial3D.new()
	r_mat.albedo_color = Color(0.35, 0.38, 0.42)
	r_mesh.material = r_mat
	r_mesh_inst.mesh = r_mesh
	r_mesh_inst.position = pos
	add_child(r_mesh_inst)
