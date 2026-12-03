class_name BlockConveyorController
extends Area3D

## Controlador físico en tiempo de ejecución para el bloque Cinta Transportadora en vehículos/factorías (RSD)
## Ancla suavemente los recursos a la superficie rodante y reduce su escala para paso fluido sin atascos ni rebotes.
@export var belt_speed: float = 2.2
@export var is_active: bool = true

var visual_node: Node3D = null
var _tracked_bodies: Array[RigidBody3D] = []

func _ready() -> void:
	add_to_group("conveyors")
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)

func setup(p_visual: Node3D, p_cell_size: float = 0.5) -> void:
	visual_node = p_visual
	_ready()
	if get_child_count() == 0:
		var a_col := CollisionShape3D.new()
		var a_box := BoxShape3D.new()
		a_box.size = Vector3(p_cell_size * 0.85, p_cell_size * 0.35, p_cell_size * 0.95)
		a_col.shape = a_box
		a_col.position = Vector3(0.0, p_cell_size * 0.18, 0.0)
		add_child(a_col)

func _on_body_entered(body: Node3D) -> void:
	if body is RigidBody3D and not _tracked_bodies.has(body):
		var rb := body as RigidBody3D
		_tracked_bodies.append(rb)
		var count: int = rb.get_meta("on_conveyor_count", 0)
		rb.set_meta("on_conveyor_count", count + 1)
		# Disipar velocidades caóticas angulares y ascendentes al ingresar a la cinta
		rb.angular_velocity = Vector3.ZERO
		var basis_to_use: Basis = _get_basis()
		var up: Vector3 = basis_to_use.y.normalized()
		var upward_v: float = rb.linear_velocity.dot(up)
		if upward_v > 0.1:
			rb.linear_velocity -= up * upward_v

func _on_body_exited(body: Node3D) -> void:
	if body is RigidBody3D:
		var rb := body as RigidBody3D
		_tracked_bodies.erase(rb)
		if is_instance_valid(rb):
			var count: int = maxi(0, int(rb.get_meta("on_conveyor_count", 1)) - 1)
			rb.set_meta("on_conveyor_count", count)
			if count == 0:
				_restore_scale_smoothly(rb)

func _restore_scale_smoothly(rb: RigidBody3D) -> void:
	if not is_instance_valid(rb) or rb.is_queued_for_deletion():
		return
	var tw = rb.create_tween()
	if tw != null:
		tw.tween_property(rb, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _get_basis() -> Basis:
	if visual_node != null and visual_node.is_inside_tree():
		return visual_node.global_transform.basis
	elif is_inside_tree():
		return global_transform.basis
	elif visual_node != null:
		return visual_node.transform.basis
	return transform.basis

func _get_center_pos() -> Vector3:
	if visual_node != null and visual_node.is_inside_tree():
		return visual_node.global_position
	elif is_inside_tree():
		return global_position
	elif visual_node != null:
		return visual_node.position
	return position

func _physics_process(delta: float) -> void:
	if not is_active or _tracked_bodies.is_empty():
		return

	var basis_to_use: Basis = _get_basis()
	var fwd: Vector3 = basis_to_use.z.normalized()
	var up: Vector3 = basis_to_use.y.normalized()
	var right: Vector3 = basis_to_use.x.normalized()
	var center_pos: Vector3 = _get_center_pos()

	for i in range(_tracked_bodies.size() - 1, -1, -1):
		var rb = _tracked_bodies[i]
		if not is_instance_valid(rb) or rb.is_queued_for_deletion():
			_tracked_bodies.remove_at(i)
			continue
		var is_absorbed: bool = bool(rb.get("is_being_absorbed")) if "is_being_absorbed" in rb else false
		if rb.freeze or is_absorbed:
			continue

		# 1. Reducción de escala para pasar libremente por túneles y cintas sin atascarse
		var target_scale := Vector3.ONE * 0.52
		if rb.scale.length_squared() > (target_scale.length_squared() + 0.01):
			rb.scale = rb.scale.move_toward(target_scale, delta * 3.5)

		var rb_pos: Vector3 = rb.global_position if rb.is_inside_tree() else rb.position
		var rel_pos := rb_pos - center_pos

		# 2. Anclaje vertical: evitar que salgan volando anulando velocidades ascendentes libres
		var upward_vel: float = rb.linear_velocity.dot(up)
		if upward_vel > 0.05:
			rb.linear_velocity -= up * (upward_vel * 0.85)

		# Fijar cota vertical hacia la superficie de la cinta (contacto directo)
		var target_h: float = 0.04 * rb.scale.y
		var cur_h: float = rel_pos.dot(up)
		var h_diff: float = target_h - cur_h
		rb.apply_central_force(up * h_diff * rb.mass * 45.0)

		# 3. Centrado lateral suave entre las barandillas
		var lat_offset: float = rel_pos.dot(right)
		if absf(lat_offset) > 0.01:
			var lat_vel: float = rb.linear_velocity.dot(right)
			rb.linear_velocity -= right * (lat_vel * 0.4)
			rb.apply_central_force(-right * lat_offset * rb.mass * 30.0)

		# 4. Transporte frontal continuo y fluido a lo largo del eje Z de la cinta
		var current_fwd_vel: float = rb.linear_velocity.dot(fwd)
		if current_fwd_vel < belt_speed:
			var push_force = fwd * (belt_speed - current_fwd_vel) * rb.mass * 20.0
			rb.apply_central_force(push_force)
