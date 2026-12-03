## dyno_station.gd
## Estación de banco de pruebas estático (Dinamómetro / Fijación) para el Arnés de Validación Física.
##
## Permite fijar o restringir el chasis del vehículo mediante un anclaje físico (Generic6DOFJoint3D o StaticBody3D)
## para ejecutar ensayos de estrés de engranajes, torsión sostenida o comprobación de relación de transmisión
## sin desplazamiento por la pista.

class_name DynoStation
extends Node3D

signal vehicle_clamped(chassis: RigidBody3D)
signal vehicle_released(chassis: RigidBody3D)

@export var is_active: bool = true

var anchor_body: StaticBody3D = null
var clamp_joint: Generic6DOFJoint3D = null
var clamped_chassis: RigidBody3D = null

func _ready() -> void:
	_ensure_anchor_structure()

func _ensure_anchor_structure() -> void:
	anchor_body = get_node_or_null("DynoAnchor") as StaticBody3D
	if anchor_body == null:
		anchor_body = StaticBody3D.new()
		anchor_body.name = "DynoAnchor"
		add_child(anchor_body)

		# Colisión del Dyno
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(4.0, 0.4, 6.0)
		col.shape = box
		col.position = Vector3(0, -0.2, 0)
		anchor_body.add_child(col)

		# Plataforma visual del Dyno (superficie industrial visible)
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = "DynoVisualPlatform"
		var box_mesh := BoxMesh.new()
		box_mesh.size = Vector3(4.0, 0.4, 6.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.22, 0.25, 0.28, 1.0)
		mat.roughness = 0.6
		mat.metallic = 0.7
		box_mesh.material = mat
		mesh_inst.mesh = box_mesh
		mesh_inst.position = Vector3(0, -0.2, 0)
		anchor_body.add_child(mesh_inst)

		# Marco perimetral y mordazas de sujeción (amarillo de seguridad)
		var frame_inst := MeshInstance3D.new()
		frame_inst.name = "DynoVisualFrame"
		var frame_mesh := BoxMesh.new()
		frame_mesh.size = Vector3(4.2, 0.25, 6.2)
		var frame_mat := StandardMaterial3D.new()
		frame_mat.albedo_color = Color(0.85, 0.55, 0.1, 1.0)
		frame_mat.roughness = 0.4
		frame_mat.metallic = 0.3
		frame_mesh.material = frame_mat
		frame_inst.mesh = frame_mesh
		frame_inst.position = Vector3(0, -0.3, 0)
		anchor_body.add_child(frame_inst)

		# Postes laterales de anclaje
		var post_l := MeshInstance3D.new()
		post_l.name = "DynoPostLeft"
		var post_mesh := BoxMesh.new()
		post_mesh.size = Vector3(0.3, 1.2, 0.3)
		post_mesh.material = frame_mat
		post_l.mesh = post_mesh
		post_l.position = Vector3(-1.8, 0.5, 0)
		anchor_body.add_child(post_l)

		var post_r := MeshInstance3D.new()
		post_r.name = "DynoPostRight"
		post_r.mesh = post_mesh
		post_r.position = Vector3(1.8, 0.5, 0)
		anchor_body.add_child(post_r)

func clamp_vehicle(p_chassis: RigidBody3D) -> bool:
	if p_chassis == null or not is_instance_valid(p_chassis):
		return false

	release_vehicle()
	clamped_chassis = p_chassis

	_ensure_anchor_structure()

	# Crear junta 6DOF para anclar traslación lineal pero permitir que la suspensión trabaje
	clamp_joint = Generic6DOFJoint3D.new()
	clamp_joint.name = "DynoClampJoint"
	add_child(clamp_joint)

	clamp_joint.global_position = clamped_chassis.global_position
	clamp_joint.node_a = anchor_body.get_path()
	clamp_joint.node_b = clamped_chassis.get_path()

	# Bloquear traslación X, Y, Z
	clamp_joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	clamp_joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	clamp_joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)

	# Bloquear rotación Yaw (Y) para que no gire sobre sí mismo
	clamp_joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)

	vehicle_clamped.emit(clamped_chassis)
	return true

func release_vehicle() -> void:
	if clamp_joint != null and is_instance_valid(clamp_joint):
		clamp_joint.queue_free()
		clamp_joint = null

	if clamped_chassis != null and is_instance_valid(clamped_chassis):
		vehicle_released.emit(clamped_chassis)

	clamped_chassis = null

func is_vehicle_clamped() -> bool:
	return clamped_chassis != null and is_instance_valid(clamped_chassis)
