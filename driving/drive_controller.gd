## drive_controller.gd
## Controlador físico de vehículo en RSD basado en vehicle_controller_v1.gd (~85 líneas).
## Incluye:
##   • Dirección directa con auto-centrado servo (vehicle_controller_v1.gd)
##   • Tracción por HingeJoint3D con rueda libre (free rolling) al soltar acelerador
##   • Tren motriz con cálculo de relación de transmisión (Gear Ratio) y distribución de torque
##   • Animación cinemática en tiempo real de rotación de engranajes y ejes
##   • Modulación por curva de potencia (RPM) y curva de tracción (agarre/deslizamiento)
##   • Límite de torque máximo por rueda (max_wheel_torque)

class_name DriveController
extends Node

const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const InputSystem = preload("res://core/input_system.gd")
const FluidStats = preload("res://core/fluid_stats.gd")
const SurfaceDetector = preload("res://driving/surface_material_detector.gd")

# ── Configuración de Dirección ───────────────────────────────────────────────
@export_group("Configuración de Dirección")
@export var max_steer_angle_deg: float = 30.0
@export var steer_speed: float = 5.0
@export var auto_center: bool = true
@export var return_speed: float = 8.0
@export var steer_force: float = 1500.0

# ── Configuración de Tracción y Curvas ────────────────────────────────────────
@export_group("Configuración de Motor y Ruedas")
@export var max_wheel_speed: float = 35.0
@export var max_wheel_torque: float = 2500.0
@export var motor_force: float = 600.0
@export var motor_curve: Curve = null
@export var traction_curve: Curve = null

var chassis: RigidBody3D = null
var steer_joints: Array[HingeJoint3D] = []
var traction_joints: Array[HingeJoint3D] = []
var wheel_bodies: Array[RigidBody3D] = []
var input_bus: InputSystem.InputBus = null

# Tren Motriz y Engranajes
var powertrain_result: PowertrainSolver.PowertrainResult = null
var gear_rotators: Array[Dictionary] = [] # Array de { "node": Node3D, "speed_mult": float }

var engine_power: float = 500.0
var has_engine: bool = false
var has_wheels: bool = false

# Telemetría para HUD
var gear_ratio_display: String = "1.0 : 1"
var current_rpm: float = 800.0
var current_torque: float = 0.0
var speed_kmh: float = 0.0
var power_band_desc: String = "Ralentí"
var steer_angle_display: String = "🎯 Dir: 0 ruedas"

# Aerodinámica y Física de Fluidos (Etapa 4)
var fluid_stats: FluidStats = null
var aero_drag_newtons: float = 0.0
var aero_downforce_newtons: float = 0.0
var aero_telemetry_display: String = "💨 Drag: 0 N | Down: 0 N"

# Física de Superficies y Fricción Diferenciada (Etapa 7 - Fase 7.6)
var current_surface_mu: float = 1.05
var current_surface_crr: float = 0.012
var current_surface_type: String = "asphalt"
var surface_telemetry_display: String = "🛣️ Asfalto (μ=1.05)"

# Override programático de controles (pruebas físicas / autopiloto)
var control_override_active: bool = false
var override_throttle: float = 0.0
var override_steer: float = 0.0
var override_brake: bool = false

# Estado de Rotura y Fatiga de Transmisión (Etapa 2)
var _broken_gears: Dictionary = {}    ## PartConfig -> bool
var _gear_fatigue: Dictionary = {}    ## PartConfig -> float (tiempo acumulado de sobrepar)
var is_transmission_broken: bool = false
var broken_summary: String = ""

func _ready() -> void:
	if motor_curve == null:
		motor_curve = _create_default_motor_curve()
	if traction_curve == null:
		traction_curve = _create_default_traction_curve()

	for joint in traction_joints:
		if is_instance_valid(joint):
			_set_motor_active(joint, false)

	var limite_rad: float = deg_to_rad(max_steer_angle_deg)
	for joint in steer_joints:
		if is_instance_valid(joint):
			joint.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
			joint.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -limite_rad)
			joint.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, limite_rad)
			joint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)

func setup(
	p_chassis: RigidBody3D,
	p_steer_joints: Array[HingeJoint3D],
	p_traction_joints: Array[HingeJoint3D],
	p_wheel_bodies: Array[RigidBody3D],
	p_powertrain_or_torque: Variant,
	p_rotators_or_has_engine: Variant = null,
	p_has_engine: bool = false,
	p_has_wheels: bool = false,
	p_input_bus: Variant = null
) -> void:
	chassis = p_chassis
	steer_joints = p_steer_joints
	traction_joints = p_traction_joints
	wheel_bodies = p_wheel_bodies

	_broken_gears.clear()
	_gear_fatigue.clear()
	is_transmission_broken = false
	broken_summary = ""

	if p_input_bus is InputSystem.InputBus:
		input_bus = p_input_bus as InputSystem.InputBus
	else:
		input_bus = null

	if p_powertrain_or_torque is PowertrainSolver.PowertrainResult:
		powertrain_result = p_powertrain_or_torque as PowertrainSolver.PowertrainResult
		gear_rotators.clear()
		if p_rotators_or_has_engine is Array:
			for item in p_rotators_or_has_engine:
				if item is Dictionary:
					gear_rotators.append(item)
		has_engine = p_has_engine
		has_wheels = p_has_wheels
		engine_power = powertrain_result.total_torque
	else:
		# Sobrecarga para llamadas simples (tests antiguos con float)
		engine_power = float(p_powertrain_or_torque)
		has_engine = bool(p_rotators_or_has_engine)
		has_wheels = p_has_engine
		powertrain_result = null
		gear_rotators.clear()

	if powertrain_result != null:
		if powertrain_result.powered_wheel_indices.is_empty():
			gear_ratio_display = "⚠️ Ruedas desconectadas (sin tracción)"
		else:
			var r: float = powertrain_result.total_ratio
			if is_equal_approx(r, 1.0):
				gear_ratio_display = "1.0 : 1 (Directa)"
			elif r > 1.05:
				gear_ratio_display = "%.1f : 1 (Reducción)" % r
			else:
				gear_ratio_display = "%.2f : 1 (Overdrive)" % r
	else:
		gear_ratio_display = "1.0 : 1 (Directa)"

	if motor_curve == null:
		motor_curve = _create_default_motor_curve()
	if traction_curve == null:
		traction_curve = _create_default_traction_curve()

func _set_motor_active(joint: HingeJoint3D, active: bool) -> void:
	joint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, active)
	if not active:
		joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, 0.0)

func _physics_process(delta: float) -> void:
	if chassis == null or not is_instance_valid(chassis):
		return

	# Actualización del Bus de Entradas y Sensores (Etapa 3)
	if input_bus != null:
		input_bus.update(delta)
		var spd_src = input_bus.sources.get("sensor_speed", null)
		if spd_src != null and spd_src.has_method("set_speed"):
			spd_src.set_speed(speed_kmh)
		var alt_src = input_bus.sources.get("sensor_alt", null)
		if alt_src != null and alt_src.has_method("set_altitude"):
			alt_src.set_altitude(chassis.global_position.y if chassis.is_inside_tree() else chassis.position.y)

	# Inputs de Dirección y Aceleración por teclado (fallback global)
	var volante: float = 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		volante -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		volante += 1.0

	var throttle: float = 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		throttle += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		throttle -= 1.0

	var brake: bool = Input.is_physical_key_pressed(KEY_SPACE) or Input.is_action_pressed("ui_select")
	if control_override_active:
		volante = override_steer
		throttle = override_throttle
		brake = override_brake

	# Si hay InputBus conectado, modular throttle y brake desde los cables
	if input_bus != null:
		for w in input_bus.wires:
			if w.target_port == "throttle":
				throttle = input_bus.get_port_scalar(w.target_pos, "throttle")
				break
		for w in input_bus.wires:
			if w.target_port == "brake":
				if input_bus.get_port_scalar(w.target_pos, "brake") > 0.5:
					brake = true
					break

	# 1. Dirección Desacoplada con Retorno Automático (Entrada -> Reacción por Rueda)
	var active_steer_count: int = 0
	var first_steer_deg: float = 0.0

	for joint in steer_joints:
		if not is_instance_valid(joint):
			continue
		active_steer_count += 1
		var joint_steer_val: float = volante
		if input_bus != null and joint.has_meta("wheel_pos"):
			var w_pos: Vector3i = joint.get_meta("wheel_pos")
			if input_bus.has_wire_for_port(w_pos, "steer"):
				var port_val: float = input_bus.get_port_scalar(w_pos, "steer")
				if absf(port_val) > 0.01:
					joint_steer_val = port_val
				else:
					var wire = input_bus.get_wire_for_port(w_pos, "steer")
					var mult: float = -1.0 if wire.inverted else 1.0
					joint_steer_val = volante * mult

		var vel: float = 0.0
		var mangueta := joint.get_node_or_null(joint.node_b) as Node3D
		var brazo := joint.get_node_or_null(joint.node_a) as Node3D
		if mangueta != null and brazo != null:
			var transform_local: Transform3D = brazo.global_transform.affine_inverse() * mangueta.global_transform
			var angulo_actual: float = transform_local.basis.get_euler().y
			if active_steer_count == 1:
				first_steer_deg = rad_to_deg(angulo_actual)

			if absf(joint_steer_val) > 0.05:
				vel = -steer_speed * joint_steer_val
			else:
				if auto_center and absf(angulo_actual) > 0.01:
					vel = angulo_actual * return_speed
		else:
			if absf(joint_steer_val) > 0.05:
				vel = -steer_speed * joint_steer_val

		joint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, vel)
		joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, steer_force)

	if active_steer_count > 0:
		steer_angle_display = "🎯 Dir: %d ruedas (%+.0f°)" % [active_steer_count, first_steer_deg]
	else:
		steer_angle_display = "🎯 Dir: Fija (0 ruedas)"

	# 2. Modulación por Curvas, RPM y Tren Motriz
	var avg_wheel_spd: float = 0.0
	var valid_wheels: int = 0
	for wb in wheel_bodies:
		if is_instance_valid(wb):
			avg_wheel_spd += wb.angular_velocity.length()
			valid_wheels += 1
	if valid_wheels > 0:
		avg_wheel_spd /= float(valid_wheels)

	var b_chassis: Basis = chassis.global_transform.basis if chassis.is_inside_tree() else chassis.transform.basis
	var fwd_speed: float = chassis.linear_velocity.dot(-b_chassis.z)
	speed_kmh = absf(chassis.linear_velocity.length()) * 3.6
	var final_ratio: float = powertrain_result.total_ratio if powertrain_result != null else 1.0

	# Dinámica de RPM del motor (ralentí 800 RPM hasta 3200 RPM con acelerador)
	var throttle_abs := absf(throttle)
	var target_rpm: float = 800.0 + (throttle_abs * 2400.0)
	var wheel_coupled_rpm := (avg_wheel_spd / TAU) * 60.0 * final_ratio
	target_rpm = maxf(target_rpm, wheel_coupled_rpm)
	current_rpm = lerpf(current_rpm, target_rpm, delta * 6.0)

	# 3. Animación Cinemática de Engranajes y Ejes en Tiempo Real
	if not gear_rotators.is_empty():
		var engine_rad_s: float = (current_rpm / 60.0) * TAU
		var rot_sign: float = signf(throttle) if throttle_abs > 0.05 else (1.0 if fwd_speed >= -0.1 else -1.0)
		for entry in gear_rotators:
			var rot_node: Node3D = entry.get("node")
			var mult: float = entry.get("speed_mult", 0.0)
			if absf(mult) < 0.001:
				continue
			if rot_node != null and is_instance_valid(rot_node):
				rot_node.rotate_y(mult * engine_rad_s * rot_sign * delta)

	# Evaluación de curva de motor y curva de agarre
	var rpm_factor: float = clampf((current_rpm - 800.0) / 2400.0, 0.0, 1.0)
	if throttle_abs > 0.05:
		rpm_factor = maxf(rpm_factor, 0.15)
	var motor_factor: float = motor_curve.sample_baked(rpm_factor) if motor_curve != null else 1.0

	if rpm_factor < 0.25:
		power_band_desc = "Arranque (Bajas RPM)"
	elif rpm_factor <= 0.75:
		power_band_desc = "Régimen Óptimo (Par Máximo)"
	else:
		power_band_desc = "Corte (Altas RPM)"

	var slip_ratio: float = clampf(absf(avg_wheel_spd * 0.5 - absf(fwd_speed)) / 4.0, 0.0, 1.0)
	var grip_factor: float = traction_curve.sample_baked(slip_ratio) if traction_curve != null else 1.0

	var is_powertrain_disconnected: bool = (powertrain_result != null and powertrain_result.powered_wheel_indices.is_empty())
	if is_powertrain_disconnected:
		power_band_desc = "Sin tracción mecánica"
		gear_ratio_display = "⚠️ Ruedas desconectadas (sin tracción)"

	var base_torque: float = 0.0 if is_powertrain_disconnected else (powertrain_result.total_torque if powertrain_result != null else engine_power)
	current_torque = base_torque * motor_factor * grip_factor
	var total_wheel_force: float = clampf(current_torque, 0.0, max_wheel_torque)

	# 3.5. Simulación de Rotura Mecánica de Engranajes por Tensión y Sobrecarga ("Déjame Fallar y Repetir")
	if not is_transmission_broken and powertrain_result != null and powertrain_result.is_overstressed:
		if throttle_abs > 0.05 and has_engine:
			for g in powertrain_result.overstressed_gears:
				var gear_cfg: PartConfig = g as PartConfig
				if _broken_gears.has(gear_cfg):
					continue
				var t_gear: float = powertrain_result.gear_torques.get(gear_cfg, 0.0)
				var t_limit: float = PartData.get_gear_max_torque(gear_cfg.part_type)
				if t_limit > 0.0 and t_gear > t_limit:
					var fatigue: float = _gear_fatigue.get(gear_cfg, 0.0) + delta
					_gear_fatigue[gear_cfg] = fatigue
					# Sobrepar violento (> 1.5x límite, ej: 1000 Nm o 2000 Nm en piñón de 50 Nm): rotura casi instantánea (0.08s)
					# Sobrepar moderado (1.0x - 1.5x): rotura tras 0.35s de aceleración sostenida
					var break_threshold: float = 0.08 if t_gear >= (t_limit * 1.5) else 0.35
					if fatigue >= break_threshold:
						_break_gear(gear_cfg, t_gear, t_limit)
						break

	if is_transmission_broken:
		is_powertrain_disconnected = true
		gear_ratio_display = "💥 ¡ROTURA DE TRANSMISIÓN!"
		power_band_desc = broken_summary
		current_torque = 0.0
		total_wheel_force = 0.0

	var eff_max_spd: float = (powertrain_result.max_wheel_speed if powertrain_result != null else max_wheel_speed)
	# Velocidad angular objetivo modulada por la curva de RPM (evita aceleración binaria instantánea)
	var rpm_progression: float = clampf(current_rpm / 3200.0, 0.25, 1.0)
	var dynamic_target_vel: float = eff_max_spd * rpm_progression * throttle if not is_powertrain_disconnected else 0.0

	# 3.8. Detección Física de Superficie y Modulación por Fricción / Rodadura (Fase 7.6)
	var surface_grounded: bool = false
	if chassis.is_inside_tree() and not wheel_bodies.is_empty():
		var surf_info := SurfaceDetector.aggregate_vehicle_surface(wheel_bodies, chassis)
		surface_grounded = surf_info["grounded"]
		if surface_grounded:
			current_surface_mu = surf_info["avg_mu"]
			current_surface_crr = surf_info["avg_crr"]
			current_surface_type = surf_info["dominant_type"]
			surface_telemetry_display = surf_info["display"]
			# Aplicar resistencia a la rodadura C_rr (F_rr = m * g * C_rr)
			var horiz_vel := Vector3(chassis.linear_velocity.x, 0.0, chassis.linear_velocity.z)
			if horiz_vel.length() > 0.15:
				var rolling_force := -horiz_vel.normalized() * (chassis.mass * 9.81 * current_surface_crr)
				chassis.apply_central_force(rolling_force)
		else:
			surface_telemetry_display = surf_info["display"]

	var grip_scale: float = clampf(current_surface_mu / 1.05, 0.25, 1.15)
	var surface_wheel_force: float = total_wheel_force * grip_scale

	# 4. Tracción y Frenado en Ruedas
	for idx in traction_joints.size():
		var joint: HingeJoint3D = traction_joints[idx]
		if not is_instance_valid(joint):
			continue

		var is_driven: bool = false
		if powertrain_result != null:
			is_driven = powertrain_result.powered_wheel_indices.has(idx)
		elif has_engine:
			is_driven = true

		if brake:
			joint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
			joint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, 0.0)
			joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, max_wheel_torque * 2.0 * grip_scale)
		elif throttle_abs > 0.05 and has_engine and is_driven and surface_wheel_force > 0.01 and not is_transmission_broken:
			joint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
			joint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, dynamic_target_vel)
			joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, surface_wheel_force)
		else:
			_set_motor_active(joint, false)

	# 5. Física de Fluidos y Aerodinámica Precalculada (Etapa 4)
	if fluid_stats != null and is_instance_valid(chassis):
		var b_aero: Basis = chassis.global_transform.basis if chassis.is_inside_tree() else chassis.transform.basis
		var local_vel: Vector3 = b_aero.inverse() * chassis.linear_velocity
		var aero: Dictionary = fluid_stats.compute_aero_forces(local_vel)
		var drag_local: Vector3 = aero.get("drag_force", Vector3.ZERO)
		var down_local: Vector3 = aero.get("downforce", Vector3.ZERO)

		var drag_global: Vector3 = b_aero * drag_local
		var down_global: Vector3 = b_aero * down_local

		if drag_global.length_squared() > 0.01:
			chassis.apply_central_force(drag_global)
		if down_global.length_squared() > 0.01:
			chassis.apply_central_force(down_global)

		aero_drag_newtons = aero.get("aerodynamic_drag_newtons", 0.0)
		aero_downforce_newtons = aero.get("downforce_newtons", 0.0)
		aero_telemetry_display = "💨 Drag: %.0f N | Down: %.0f N" % [aero_drag_newtons, aero_downforce_newtons]

## Curva de potencia por defecto (par dinámico vs RPM)
static func _create_default_motor_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.35))   # Ralentí
	c.add_point(Vector2(0.55, 1.0))   # Par máximo a medio régimen
	c.add_point(Vector2(1.0, 0.65))   # Caída a altas RPM
	return c

## Curva de tracción por defecto (adherencia vs deslizamiento)
static func _create_default_traction_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.85))   # Rodadura pura
	c.add_point(Vector2(0.25, 1.0))   # Pico de agarre
	c.add_point(Vector2(0.60, 0.80))  # Deslizamiento moderado
	c.add_point(Vector2(1.0, 0.60))   # Derrape saturado
	return c

## Ejecuta la rotura mecánica por sobreesfuerzo: desprende el engranaje del chasis y corta la transmisión.
func _break_gear(gear_cfg: PartConfig, t_gear: float, t_limit: float) -> void:
	_broken_gears[gear_cfg] = true
	is_transmission_broken = true
	var p_name: String = PartData.get_part_name(gear_cfg.part_type)
	broken_summary = "Cizallamiento en %s (%.0f Nm > %.0f Nm límite)" % [p_name, t_gear, t_limit]
	gear_ratio_display = "💥 ¡ROTURA DE %s!" % p_name.to_upper()
	power_band_desc = broken_summary

	# Cortar el par entregado y desconectar tracción
	if powertrain_result != null:
		powertrain_result.powered_wheel_indices.clear()
		powertrain_result.total_torque = 0.0

	for entry in gear_rotators:
		entry["speed_mult"] = 0.0

	for joint in traction_joints:
		if is_instance_valid(joint):
			_set_motor_active(joint, false)

	# Localizar la entrada del engranaje en gear_rotators
	var target_entry: Dictionary = {}
	for entry in gear_rotators:
		if entry.get("config") == gear_cfg:
			target_entry = entry
			break

	var visual_node: Node3D = target_entry.get("visual") as Node3D
	if visual_node != null and is_instance_valid(visual_node):
		var orig_trans := visual_node.global_transform if visual_node.is_inside_tree() else visual_node.transform
		var old_parent := visual_node.get_parent()
		if old_parent != null:
			old_parent.remove_child(visual_node)

		var broken_body := RigidBody3D.new()
		broken_body.name = "BrokenGear_%d" % gear_cfg.compute_hash()
		broken_body.global_transform = orig_trans
		broken_body.mass = PartData.get_mass(gear_cfg.part_type)
		broken_body.can_sleep = false

		var pmat := PhysicsMaterial.new()
		pmat.friction = 0.8
		pmat.bounce = 0.45
		broken_body.physics_material_override = pmat

		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		var g_rad: float = float(PartData.get_gear_radius(gear_cfg.part_type)) * (0.5 * 0.33)
		cyl.radius = maxf(0.12, g_rad)
		cyl.height = 0.15
		col.shape = cyl
		broken_body.add_child(col)

		visual_node.position = Vector3.ZERO
		broken_body.add_child(visual_node)

		var vroot := get_parent()
		if vroot != null and is_instance_valid(vroot):
			vroot.add_child(broken_body)
		elif get_tree() != null and get_tree().current_scene != null:
			get_tree().current_scene.add_child(broken_body)

		if chassis != null and is_instance_valid(chassis):
			chassis.add_collision_exception_with(broken_body)
			broken_body.add_collision_exception_with(chassis)

		# Impulso físico de eyección (el engranaje roto salta despedido con giro descontrolado)
		var base_vel := chassis.linear_velocity if (chassis != null and is_instance_valid(chassis)) else Vector3.ZERO
		var eject_impulse := Vector3(randf_range(-2.0, 2.0), randf_range(3.0, 6.0), randf_range(-2.0, 2.0))
		broken_body.linear_velocity = base_vel + eject_impulse
		broken_body.angular_velocity = Vector3(randf_range(-25.0, 25.0), randf_range(-25.0, 25.0), randf_range(-25.0, 25.0))
		print("[DriveController] 💥 Engranaje destruido por exceso de par: %.1f Nm (Límite: %.1f Nm)" % [t_gear, t_limit])
