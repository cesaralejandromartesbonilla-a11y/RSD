## scene_setup_camera.gd
## Cámara orbital del menú principal y cámara de seguimiento en modo conducción,
## junto con la actualización de telemetría del HUD.

class_name SceneSetupCamera
extends RefCounted

var target: Node3D = null
var yaw_deg: float = 0.0
var pitch_deg: float = 22.0
var dist: float = 8.0
var min_dist: float = 3.5
var max_dist: float = 20.0
var menu_angle: float = 0.0

func reset_target() -> void:
	target = null

func attach(camera: Camera3D, new_target: Node3D) -> void:
	target = new_target
	yaw_deg = 0.0
	pitch_deg = 22.0
	dist = 8.0
	if camera != null and target != null:
		var target_pos := target.global_position + Vector3(0.0, 0.8, 0.0)
		camera.global_position = target_pos + Vector3(0.0, 3.0, 7.0)
		camera.look_at(target_pos, Vector3.UP)

func handle_drive_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			yaw_deg -= mm.relative.x * 0.35
			pitch_deg = clampf(pitch_deg - mm.relative.y * 0.35, -15.0, 75.0)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			dist = clampf(dist - 0.6, min_dist, max_dist)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			dist = clampf(dist + 0.6, min_dist, max_dist)

func update_menu_camera(camera: Camera3D, delta: float) -> void:
	if camera == null:
		return
	menu_angle += delta * 0.14
	camera.global_position = Vector3(sin(menu_angle) * 14.0, 7.5, cos(menu_angle) * 14.0)
	camera.look_at(Vector3(0.0, 0.8, 0.0), Vector3.UP)

func update_drive_camera(camera: Camera3D, delta: float) -> void:
	if target == null or camera == null:
		return
	var target_pos := target.global_position + Vector3(0.0, 0.8, 0.0)
	var yaw_rad := deg_to_rad(yaw_deg)
	var pitch_rad := deg_to_rad(pitch_deg)
	var offset := Vector3(
		dist * cos(pitch_rad) * sin(yaw_rad),
		dist * sin(pitch_rad),
		dist * cos(pitch_rad) * cos(yaw_rad)
	)
	camera.global_position = camera.global_position.lerp(target_pos + offset, delta * 8.0)
	camera.look_at(target_pos, Vector3.UP)

static func push_drive_telemetry(hud: Node, vehicle_spawner: Node3D) -> void:
	if hud == null or vehicle_spawner == null or not hud.has_method("update_drive_telemetry"):
		return
	var ctrl: Variant = vehicle_spawner.get("drive_controller")
	if ctrl == null:
		return
	hud.call(
		"update_drive_telemetry",
		ctrl.get("gear_ratio_display"),
		ctrl.get("current_rpm"),
		ctrl.get("current_torque"),
		ctrl.get("speed_kmh"),
		ctrl.get("power_band_desc"),
		ctrl.get("steer_angle_display"),
		ctrl.get("aero_telemetry_display"),
		ctrl.get("surface_telemetry_display"),
		ctrl.get("water_telemetry_display")
	)
