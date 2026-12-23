## arcade_drive_backend.gd
## Backend de conducción Arcade estilo Trailmakers (Fase A1):
##   • Cuerpo rígido único (RigidBody3D) sin cadenas frágiles de joints.
##   • Suspensión por raycast vertical (F = k·x - c·v) con amortiguación estable.
##   • Agarre longitudinal/lateral directo calibrado por superficie y compuesto.
##   • Auto-enderezado suave y control aéreo ligero cuando no hay ruedas en el suelo.

class_name ArcadeDriveBackend
extends "res://driving/backends/drive_backend.gd"

const SurfaceDetector = preload("res://driving/surface_material_detector.gd")
const SuspensionMeshBuilder = preload("res://core/meshes/suspension_mesh_builder.gd")
const ArcadeDriftFX = preload("res://driving/backends/arcade_drift_fx.gd")
const ArcadeSkidAudio = preload("res://driving/backends/arcade_skid_audio.gd")
const ArcadeSkidMarks = preload("res://driving/backends/arcade_skid_marks.gd")

var wheel_specs: Array[Dictionary] = []
var chassis: RigidBody3D = null
var max_steer_deg: float = 30.0
var steer_angle_rad: float = 0.0
var grounded_count: int = 0
var avg_wheel_omega: float = 0.0
var dominant_surface_mu: float = 1.05
var dominant_surface_crr: float = 0.012
var dominant_surface_type: String = "asphalt"
var dominant_surface_display: String = "🛣️ Asfalto (μ=1.05)"
var is_drifting: bool = false
var is_airborne: bool = false

var _prev_compressions: Array[float] = []
var _was_grounded: Array[bool] = []
var _wheel_spin_angles: Array[float] = []

## Parámetros de game feel (Trailmakers equilibrado)
var lateral_grip: float = 8.5
var arcade_force_scale: float = 28.0  ## Convierte torque_output (escala impulso 60Hz) a Newtons continuos
var air_pitch_torque: float = 1400.0
var air_yaw_torque: float = 950.0
var upright_strength: float = 3.2
var upright_damping: float = 1.8

## Ajustes rápidos de game feel (Arcade A4), persistidos en user://settings.cfg.
var steer_sensitivity: float = 1.0       ## 0.5..1.5
var air_control_scale: float = 1.0       ## 0.0..2.0
var suspension_stiffness_scale: float = 1.0  ## 0.6..1.6

var _skid_audio: ArcadeSkidAudio = null
var _skid_marks: ArcadeSkidMarks = null
var _drift_intensity: float = 0.0

func get_backend_id() -> String:
	return "arcade"

func configure(p_chassis: RigidBody3D, p_wheel_specs: Array[Dictionary], p_max_steer_deg: float = 30.0) -> void:
	chassis = p_chassis
	wheel_specs = p_wheel_specs
	max_steer_deg = p_max_steer_deg
	_prev_compressions.resize(wheel_specs.size())
	_prev_compressions.fill(0.0)
	_was_grounded.resize(wheel_specs.size())
	_was_grounded.fill(false)
	_wheel_spin_angles.resize(wheel_specs.size())
	_wheel_spin_angles.fill(0.0)
	# A4: audio y marcas de derrape viven mientras viva el chasis.
	_skid_audio = ArcadeSkidAudio.new()
	_skid_audio.attach(chassis)
	var parent: Node3D = null
	if chassis != null:
		parent = chassis.get_parent() as Node3D
	if parent != null:
		_skid_marks = ArcadeSkidMarks.create(parent)

func apply_steering(
	steer_input: float,
	_steer_joints: Array[HingeJoint3D],
	_relay_steer_joints: Array[HingeJoint3D],
	_input_bus: InputSystem.InputBus,
	cfg: Dictionary
) -> Dictionary:
	var steer_spd: float = float(cfg.get("steer_speed", 5.0)) * 1.4
	var ret_spd: float = float(cfg.get("return_speed", 8.0)) * 1.3
	var steer_scale: float = clampf(float(cfg.get("steer_scale", 1.0)), 0.1, 1.0)
	var max_rad: float = deg_to_rad(max_steer_deg * steer_scale) * clampf(steer_sensitivity, 0.5, 1.5)
	var target_rad: float = -steer_input * max_rad
	var rate: float = steer_spd if absf(steer_input) > 0.05 else ret_spd
	steer_angle_rad = move_toward(steer_angle_rad, target_rad, rate * (1.0 / 60.0))

	var steer_count: int = 0
	for ws in wheel_specs:
		if bool(ws.get("is_front", false)):
			steer_count += 1
			var inv_mult: float = -1.0 if bool(ws.get("steer_inverted", false)) else 1.0
			var piv := ws.get("visual_pivot") as Node3D
			if piv != null and is_instance_valid(piv):
				piv.rotation.y = steer_angle_rad * inv_mult

	var display: String = (
		"🎯 Arcade: %d ruedas (%+.0f°)" % [steer_count, rad_to_deg(steer_angle_rad)]
		if steer_count > 0
		else "🎯 Arcade: Fija (0 ruedas)"
	)
	return { "count": steer_count, "first_deg": rad_to_deg(steer_angle_rad), "display": display }

func apply_traction_and_brakes(cmd: Dictionary) -> void:
	if chassis == null or not is_instance_valid(chassis) or not chassis.is_inside_tree():
		return
	# A4: si el chasis entró al árbol después de configure(), enganchar aquí.
	if _skid_audio == null:
		_skid_audio = ArcadeSkidAudio.new()
	if _skid_audio.player == null:
		_skid_audio.attach(chassis)
	if _skid_marks == null:
		var marks_parent: Node3D = chassis.get_parent() as Node3D
		if marks_parent != null:
			_skid_marks = ArcadeSkidMarks.create(marks_parent)
	var delta: float = maxf(float(cmd.get("delta", 1.0 / 60.0)), 0.0001)
	var throttle: float = float(cmd.get("throttle", 0.0))
	var steer: float = float(cmd.get("steer", 0.0))
	var brake: bool = bool(cmd.get("brake", false))
	var has_engine: bool = bool(cmd.get("has_engine", false))
	var total_torque: float = float(cmd.get("total_wheel_force", 0.0))
	var eff_max_spd_rad: float = maxf(float(cmd.get("eff_max_spd", 35.0)), 10.0)
	var skid_steer: bool = bool(cmd.get("skid_steering_enabled", false))

	var space := chassis.get_world_3d().direct_space_state
	var exclude: Array[RID] = [chassis.get_rid()]
	var xform := chassis.global_transform
	var up_w := xform.basis.y.normalized()
	var fwd_w := (-xform.basis.z).normalized()
	var right_w := xform.basis.x.normalized()
	var down_w := -up_w

	var n_wheels: int = wheel_specs.size()
	var mass_per_wheel: float = chassis.mass / maxf(float(n_wheels), 1.0)
	var fwd_speed: float = chassis.linear_velocity.dot(fwd_w)

	grounded_count = 0
	is_drifting = false
	var mu_sum: float = 0.0
	var crr_sum: float = 0.0
	var last_type: String = "asphalt"
	var last_label: String = "🛣️ Asfalto"
	var omega_sum: float = 0.0
	var max_lat: float = 0.0
	var stiffness: float = clampf(suspension_stiffness_scale, 0.6, 1.6)

	var driven_count: int = 0
	for ws in wheel_specs:
		if bool(ws.get("is_driven", true)):
			driven_count += 1
	driven_count = maxi(driven_count, 1)

	for i in n_wheels:
		var ws: Dictionary = wheel_specs[i]
		var local_pos: Vector3 = ws.get("local_pos", Vector3.ZERO)
		var wheel_r: float = maxf(float(ws.get("radius", 0.35)), 0.1)
		var rest_len: float = maxf(float(ws.get("rest_len", 0.30)), 0.1)
		var spring_k: float = float(ws.get("spring_k", chassis.mass * 18.0))
		var damper_c: float = float(ws.get("damper_c", chassis.mass * 3.0))
		var is_front: bool = bool(ws.get("is_front", false))
		var is_driven: bool = bool(ws.get("is_driven", true))
		var compound: String = str(ws.get("tire_compound", "street"))

		# Origen de raycast un poco por encima del buje en reposo
		var anchor_local := local_pos + Vector3(0.0, rest_len, 0.0)
		var ray_start := xform * anchor_local
		var ray_len := rest_len + wheel_r + 0.08
		var query := PhysicsRayQueryParameters3D.create(ray_start, ray_start + down_w * ray_len)
		query.exclude = exclude
		var hit := space.intersect_ray(query)

		var visual_dy: float = -rest_len * 0.25
		var wheel_drifting: bool = false
		var wheel_surf_type: String = "asphalt"
		var wheel_omega_signed: float = fwd_speed / wheel_r
		if not hit.is_empty():
			grounded_count += 1
			var hit_pos: Vector3 = hit["position"]
			var dist: float = ray_start.distance_to(hit_pos)
			var compression: float = clampf((rest_len + wheel_r) - dist, 0.0, rest_len + wheel_r * 0.5)
			var comp_vel: float = clampf((compression - _prev_compressions[i]) / delta, -4.0, 4.0) if _was_grounded[i] else 0.0
			_prev_compressions[i] = compression
			_was_grounded[i] = true
			visual_dy = clampf(compression - rest_len * 0.4, -rest_len * 0.6, rest_len)

			var normal_w: Vector3 = (hit.get("normal", Vector3.UP) as Vector3).normalized()
			var spring_f: float = maxf(0.0, compression * spring_k * stiffness + comp_vel * damper_c * stiffness)
			var offset := hit_pos - chassis.global_position
			chassis.apply_force(normal_w * spring_f, offset)

			# Superficie y compuesto
			var surf_info := _sample_surface(hit, compound)
			var mu: float = float(surf_info["mu"])
			mu_sum += mu
			crr_sum += float(surf_info["crr"])
			last_type = str(surf_info["surface_type"])
			last_label = str(surf_info["label"])

			# Velocidad en el punto de contacto
			var pt_vel: Vector3 = chassis.linear_velocity + chassis.angular_velocity.cross(offset)
			var inv_mult: float = -1.0 if bool(ws.get("steer_inverted", false)) else 1.0
			var w_steer: float = steer_angle_rad * inv_mult if is_front else 0.0
			var w_fwd := (fwd_w.rotated(up_w, w_steer) if is_front else fwd_w).normalized()
			var w_right := (right_w.rotated(up_w, w_steer) if is_front else right_w).normalized()
			var v_long: float = pt_vel.dot(w_fwd)
			var v_lat: float = pt_vel.dot(w_right)
			max_lat = maxf(max_lat, absf(v_lat))

			# 1. Agarre lateral (elimina efecto hielo)
			var grip_lat: float = lateral_grip * clampf(mu / 1.05, 0.30, 1.35)
			var lat_force: float = clampf(-v_lat * mass_per_wheel * grip_lat, -spring_f * mu * 1.4, spring_f * mu * 1.4)
			chassis.apply_force(w_right * lat_force, offset)

			# 2. Tracción longitudinal o frenado
			var max_long_f: float = maxf(spring_f * mu * 1.5, mass_per_wheel * 6.0 * mu)
			var drive_f: float = 0.0
			if brake:
				var brk_lim: float = float(ws.get("brake_torque", 0.0))
				var brk_mag: float = maxf(brk_lim / wheel_r, mass_per_wheel * 16.0)
				drive_f = clampf(-v_long * mass_per_wheel * 12.0, -minf(brk_mag, max_long_f), minf(brk_mag, max_long_f))
			elif has_engine and is_driven and (absf(throttle) > 0.05 or (skid_steer and absf(steer) > 0.05)):
				var cmd_val: float = throttle
				if skid_steer:
					cmd_val = clampf(throttle + (steer * 1.1 if local_pos.x < 0.0 else -steer * 1.1), -1.0, 1.0)
				var top_mps: float = maxf(eff_max_spd_rad * wheel_r, 16.0)
				var speed_taper: float = clampf(1.0 - (v_long * signf(cmd_val)) / (top_mps * 1.15), 0.0, 1.0)
				var raw_f: float = ((total_torque / wheel_r) * arcade_force_scale / float(driven_count)) * cmd_val * speed_taper
				drive_f = clampf(raw_f, -max_long_f, max_long_f)
			chassis.apply_force(w_fwd * drive_f, offset)

			# 3. Arrastre de rodadura ligero
			if absf(v_long) > 0.1:
				chassis.apply_force(-w_fwd * signf(v_long) * spring_f * float(surf_info["crr"]), offset)

			omega_sum += absf(v_long) / wheel_r
			wheel_omega_signed = v_long / wheel_r
			wheel_surf_type = str(surf_info["surface_type"])
			wheel_drifting = (absf(v_lat) > 1.8) or (brake and absf(v_long) > 3.0)
			if wheel_drifting:
				is_drifting = true
				if _skid_marks != null:
					_skid_marks.drop(i, hit_pos, normal_w, w_fwd, wheel_surf_type)
			_wheel_spin_angles[i] += wheel_omega_signed * delta
		else:
			_prev_compressions[i] = 0.0
			_was_grounded[i] = false
			var est_omega: float = (fwd_speed / wheel_r)
			_wheel_spin_angles[i] += est_omega * delta
			omega_sum += absf(est_omega)

		# Sincronización visual de rueda y suspensión
		var piv := ws.get("visual_pivot") as Node3D
		if piv != null and is_instance_valid(piv):
			piv.position = local_pos + Vector3(0.0, visual_dy, 0.0)
		var spin_n := ws.get("visual_spin") as Node3D
		if spin_n != null and is_instance_valid(spin_n):
			spin_n.rotation.x = _wheel_spin_angles[i]
		var s_vis := ws.get("susp_vis") as Node3D
		if s_vis != null and is_instance_valid(s_vis):
			SuspensionMeshBuilder.set_suspension_compression(s_vis, visual_dy, true, bool(ws.get("outer_pos_z", true)))
		var cardan := ws.get("cardan") as Node3D
		if cardan != null and is_instance_valid(cardan):
			cardan.rotate_z(wheel_omega_signed * float(ws.get("cardan_speed_mult", 1.0)) * delta)
		ArcadeDriftFX.update_wheel_particles(ws.get("drift_fx") as CPUParticles3D, wheel_drifting, wheel_surf_type)

	avg_wheel_omega = omega_sum / maxf(float(n_wheels), 1.0)
	_drift_intensity = clampf(max_lat / 4.0, 0.0, 1.0)
	if _skid_audio != null:
		_skid_audio.update(delta, is_drifting, last_type, _drift_intensity)
	if grounded_count > 0:
		is_airborne = false
		dominant_surface_mu = mu_sum / float(grounded_count)
		dominant_surface_crr = crr_sum / float(grounded_count)
		dominant_surface_type = last_type
		dominant_surface_display = "%s (μ=%.2f)%s" % [last_label, dominant_surface_mu, " • 💨 Derrape" if is_drifting else ""]
		_apply_upright_stabilization(up_w, 0.55 if grounded_count >= 2 else 1.0)
	else:
		is_airborne = true
		dominant_surface_display = "☁️ Aire (control A/D·W/S)"
		_apply_upright_stabilization(up_w, 1.0)
		var air_scale: float = clampf(air_control_scale, 0.0, 2.0)
		if absf(throttle) > 0.05:
			chassis.apply_torque(right_w * (-throttle * air_pitch_torque * air_scale))
		if absf(steer) > 0.05:
			chassis.apply_torque(up_w * (-steer * air_yaw_torque * air_scale))

func _apply_upright_stabilization(up_w: Vector3, scale: float) -> void:
	var tilt_axis: Vector3 = up_w.cross(Vector3.UP)
	if tilt_axis.length_squared() > 0.0004:
		var ang_err := asin(clampf(tilt_axis.length(), 0.0, 1.0))
		var corr := tilt_axis.normalized() * (ang_err * chassis.mass * upright_strength * scale)
		var damp := -Vector3(chassis.angular_velocity.x, 0.0, chassis.angular_velocity.z) * (chassis.mass * upright_damping * scale)
		chassis.apply_torque(corr + damp)

func _sample_surface(hit: Dictionary, tire_compound: String) -> Dictionary:
	var collider: Object = hit.get("collider")
	var st := "dirt"
	if collider is Node:
		var node := collider as Node
		if node.has_meta("surface_type"):
			st = str(node.get_meta("surface_type"))
		elif node.is_in_group("road"):
			st = "asphalt"
		elif node.is_in_group("terrain"):
			var splat = SurfaceDetector.get_biome_splat_map()
			var painted := ""
			if splat != null and splat.has_method("get_surface_at"):
				var hp: Vector3 = hit.get("position", Vector3.ZERO)
				painted = str(splat.call("get_surface_at", hp.x, hp.z))
			st = painted if painted != "" else ("dirt" if (hit.get("normal", Vector3.UP) as Vector3).y < 0.85 else "grass")
	var props := SurfaceDetector.get_surface_properties(st)
	if collider is Node and (collider as Node).has_meta("friction"):
		props["mu"] = float((collider as Node).get_meta("friction"))
	props["mu"] = clampf(float(props["mu"]) * SurfaceDetector.get_tire_surface_multiplier(tire_compound, st), 0.18, 1.45)
	props["surface_type"] = st
	return props
