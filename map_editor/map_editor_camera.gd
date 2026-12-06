#==============================================================================
# Archivo: res://map_editor/map_editor_camera.gd
# Descripción: Controlador orbital y de vuelo macro independiente para el
#              Modo Construcción de Terreno (Etapa 7).
#==============================================================================
class_name MapEditorCamera
extends RefCounted

var camera: Camera3D = null
var target: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var pitch: float = 35.0
var dist: float = 48.0
var pan_speed: float = 38.0
var boost_multiplier: float = 2.5

func handle_mouse_input(event: InputEvent, viewport: Viewport) -> bool:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			yaw -= mm.relative.x * 0.35
			pitch = clampf(pitch - mm.relative.y * 0.35, 5.0, 85.0)
			apply()
			if viewport: viewport.set_input_as_handled()
			return true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				dist = clampf(dist * 0.88, 5.0, 350.0)
				apply()
				if viewport: viewport.set_input_as_handled()
				return true
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				dist = clampf(dist * 1.12, 5.0, 350.0)
				apply()
				if viewport: viewport.set_input_as_handled()
				return true
	return false

func process_pan(delta: float) -> void:
	var mv := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): mv.z -= 1.0
	if Input.is_key_pressed(KEY_S): mv.z += 1.0
	if Input.is_key_pressed(KEY_A): mv.x -= 1.0
	if Input.is_key_pressed(KEY_D): mv.x += 1.0
	if Input.is_key_pressed(KEY_E): mv.y += 1.0
	if Input.is_key_pressed(KEY_Q): mv.y -= 1.0
	if mv != Vector3.ZERO:
		var spd := pan_speed * (boost_multiplier if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		var yr := deg_to_rad(yaw)
		var fwd := Vector3(sin(yr), 0.0, cos(yr)).normalized()
		var right := Vector3(cos(yr), 0.0, -sin(yr)).normalized()
		target += (fwd * mv.z + right * mv.x) * spd * delta + Vector3(0.0, mv.y * spd * delta, 0.0)
		apply()

func apply(fallback_owner: Node = null) -> void:
	if camera == null and fallback_owner and fallback_owner.is_inside_tree():
		camera = fallback_owner.get_viewport().get_camera_3d()
	if camera == null:
		return
	var yr := deg_to_rad(yaw)
	var pr := deg_to_rad(pitch)
	var desired_pos := target + Vector3(dist * cos(pr) * sin(yr), dist * sin(pr), dist * cos(pr) * cos(yr))
	if camera.is_inside_tree() and camera.get_world_3d():
		var space := camera.get_world_3d().direct_space_state
		if space != null:
			# Evita que la cámara atraviese el terreno al hacer zoom o bajar pitch
			var q_los := PhysicsRayQueryParameters3D.create(target + Vector3(0, 1.5, 0), desired_pos)
			var hit_los := space.intersect_ray(q_los)
			if not hit_los.is_empty():
				desired_pos = hit_los["position"] + hit_los.get("normal", Vector3.UP) * 1.2
			var q_down := PhysicsRayQueryParameters3D.create(desired_pos + Vector3(0, 20.0, 0), desired_pos - Vector3(0, 2.0, 0))
			var hit_down := space.intersect_ray(q_down)
			if not hit_down.is_empty():
				var min_y: float = float(hit_down["position"].y) + 1.5
				if desired_pos.y < min_y:
					desired_pos.y = min_y
	camera.position = desired_pos
	if camera.is_inside_tree():
		camera.look_at(target, Vector3.UP)
