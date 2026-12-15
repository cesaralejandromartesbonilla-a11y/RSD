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
const ChainMeshBuilder = preload("res://core/meshes/chain_mesh_builder.gd")
const SuspensionMeshBuilder = preload("res://core/meshes/suspension_mesh_builder.gd")
const HoseMeshBuilder = preload("res://core/meshes/hose_mesh_builder.gd")
var gear_rotators: Array[Dictionary] = [] # Array de { "node": Node3D, "speed_mult": float }
var piston_animators: Array[Dictionary] = [] # Array de { "node": Node3D, "phase": float, "stroke": float }
var suspension_animators: Array[Dictionary] = []
var wheel_brake_torques: Array[float] = []
var piston_actuators: Array[Dictionary] = []
var relay_traction_joints: Array[HingeJoint3D] = []
var relay_steer_joints: Array[HingeJoint3D] = []
var dynamic_hoses: Array[Dictionary] = []
var piston_override_cmd: float = 0.0
var chain_visuals: Array[Node3D] = []
var crank_angle_rad: float = 0.0
var audio_synth: Node = null
var skid_steering_enabled: bool = false

var engine_power: float = 500.0
var motor_inertia_rate: float = 6.0
var has_engine: bool = false
var has_wheels: bool = false
var fuel_consumption_enabled: bool = false
var has_combustion_engine: bool = false
var fuel_clusters: Array = []
var engine_stalled: bool = false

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
		if powertrain_result.dominant_motor_family != 0:
			motor_curve = PartData.get_motor_curve(powertrain_result.dominant_motor_family)
			motor_inertia_rate = PartData.get_motor_inertia_rate(powertrain_result.dominant_motor_family)
		if powertrain_result.modular_inertia_rate > 0.0:
			motor_inertia_rate = powertrain_result.modular_inertia_rate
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

func set_piston_animators(list: Array[Dictionary]) -> void:
	piston_animators = list

func set_chain_visuals(list: Array[Node3D]) -> void:
	chain_visuals = list

func set_suspension_animators(list: Array[Dictionary]) -> void:
	suspension_animators = list

func set_wheel_brake_torques(torques: Array[float]) -> void:
	wheel_brake_torques = torques

func set_piston_actuators(list: Array[Dictionary]) -> void:
	piston_actuators = list

func set_relay_traction_joints(list: Array[HingeJoint3D]) -> void:
	relay_traction_joints = list

func set_relay_steer_joints(list: Array[HingeJoint3D]) -> void:
	relay_steer_joints = list

func set_dynamic_hoses(list: Array[Dictionary]) -> void:
	dynamic_hoses = list

func set_fuel_system(enabled: bool, clusters: Array, is_combustion: bool) -> void:
	fuel_consumption_enabled = enabled
	fuel_clusters = clusters
	has_combustion_engine = is_combustion
	engine_stalled = false

func get_total_fuel_liters() -> float:
	var total: float = 0.0
	for cl in fuel_clusters:
		if cl != null and "current_liters" in cl:
			total += float(cl.current_liters)
	return total

func get_total_fuel_capacity() -> float:
	var total: float = 0.0
	for cl in fuel_clusters:
		if cl != null and "capacity_liters" in cl:
			total += float(cl.capacity_liters)
	return total

func set_audio_synth(synth: Node) -> void:
	audio_synth = synth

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

	if control_override_active:
		volante = override_steer
		throttle = override_throttle
		brake = override_brake

	# 0.5. Consumo opcional de combustible para motores de combustión
	engine_stalled = false
	if fuel_consumption_enabled and has_combustion_engine and has_engine:
		var avail_fuel: float = get_total_fuel_liters()
		if avail_fuel <= 0.0001:
			engine_stalled = true
			throttle = 0.0
		else:
			var burn_req: float = (0.25 + 1.5 * absf(throttle)) * delta
			for cl in fuel_clusters:
				if burn_req <= 0.00001:
					break
				if cl != null and float(cl.current_liters) > 0.0:
					var take: float = minf(burn_req, float(cl.current_liters))
					if cl.consume(take):
						burn_req -= take

	# 1. Dirección Desacoplada con Retorno Automático (Entrada -> Reacción por Rueda)
	var active_steer_count: int = 0
	var first_steer_deg: float = 0.0
	var all_steer_joints: Array[HingeJoint3D] = []
	all_steer_joints.append_array(steer_joints)
	all_steer_joints.append_array(relay_steer_joints)

	for joint in all_steer_joints:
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
	var target_rpm: float = 0.0 if engine_stalled else (800.0 + (throttle_abs * 2400.0))
	var wheel_coupled_rpm := (avg_wheel_spd / TAU) * 60.0 * final_ratio
	target_rpm = maxf(target_rpm, wheel_coupled_rpm)
	current_rpm = lerpf(current_rpm, target_rpm, delta * motor_inertia_rate)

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

	# 3.1. Animación de pistones y cadenas según ángulo del cigüeñal
	var d_crank_step: float = (current_rpm / 60.0) * TAU * delta
	crank_angle_rad = fmod(crank_angle_rad + d_crank_step, 4.0 * PI)
	for cv in chain_visuals:
		if cv != null and is_instance_valid(cv):
			ChainMeshBuilder.update_chain_visual(cv, d_crank_step)
	if audio_synth != null and is_instance_valid(audio_synth):
		audio_synth.set("rpm", current_rpm)
		audio_synth.set("throttle", throttle_abs)
	for p_entry in piston_animators:
		var p_node: Node3D = p_entry.get("node")
		if p_node != null and is_instance_valid(p_node):
			var phase: float = float(p_entry.get("phase", 0.0))
			var stroke: float = float(p_entry.get("stroke", 0.07))
			p_node.position.y = sin(crank_angle_rad + phase) * stroke

	# 3.2. Articulación física de suspensiones (4 brazos + giro del cardán)
	var rot_sign_s: float = signf(throttle) if throttle_abs > 0.05 else (1.0 if fwd_speed >= -0.1 else -1.0)
	for s_entry in suspension_animators:
		var s_vis: Node3D = s_entry.get("vis")
		var wb: RigidBody3D = s_entry.get("wheel")
		if s_vis != null and is_instance_valid(s_vis) and wb != null and is_instance_valid(wb) and chassis.is_inside_tree():
			var cur_y: float = chassis.to_local(wb.global_position).y
			var dy: float = cur_y - float(s_entry.get("rest_y", cur_y))
			var outer_pz: bool = bool(s_entry.get("outer_is_pos_z", true))
			SuspensionMeshBuilder.set_suspension_compression(s_vis, dy, true, outer_pz)
			var cardan: Node3D = s_entry.get("cardan")
			if cardan != null and is_instance_valid(cardan):
				cardan.rotate_z(float(s_entry.get("speed_mult", 1.0)) * (current_rpm / 60.0) * TAU * rot_sign_s * delta)

	# 3.3. Actuadores lineales de pistón (estirar / retraer con teclas mapeadas)
	for pa in piston_actuators:
		var pj := pa.get("joint") as Generic6DOFJoint3D
		var phead: RigidBody3D = pa.get("head")
		var pvis: Node3D = pa.get("vis")
		if pj == null or not is_instance_valid(pj) or phead == null or not is_instance_valid(phead):
			continue
		var cmd: float = piston_override_cmd
		if absf(cmd) < 0.01 and not control_override_active:
			var ext_k: int = int(pa.get("extend_code", KEY_E))
			var ret_k: int = int(pa.get("retract_code", KEY_Q))
			if ext_k != 0 and Input.is_physical_key_pressed(ext_k):
				cmd += 1.0
			if ret_k != 0 and Input.is_physical_key_pressed(ret_k):
				cmd -= 1.0
		var max_stroke: float = float(pa.get("stroke", 0.5))
		var spd: float = float(pa.get("speed", 1.1))
		var tgt_ext: float = clampf(float(pa.get("target_ext", 0.0)) + cmd * spd * delta, 0.0, max_stroke)
		pa["target_ext"] = tgt_ext

		if pvis != null and pvis.is_inside_tree():
			var bmount: RigidBody3D = pa.get("base_mount") as RigidBody3D
			var anchor_b: RigidBody3D = pa.get("anchor") as RigidBody3D
			if bmount != null and is_instance_valid(bmount) and bmount.is_inside_tree():
				pvis.global_transform.basis = bmount.global_transform.basis
			var cur_ext: float = pvis.to_local(phead.global_position).y
			var axis_world: Vector3 = pvis.global_transform.basis.y.normalized()
			var anchor_vel: Vector3 = anchor_b.linear_velocity if (anchor_b != null and is_instance_valid(anchor_b)) else chassis.linear_velocity
			var rel_vel: float = (phead.linear_velocity - anchor_vel).dot(axis_world)
			var force_limit: float = float(pa.get("force", 2000.0))
			var pd_force: float = clampf((tgt_ext - cur_ext) * 3200.0 - rel_vel * 180.0, -force_limit, force_limit)
			phead.apply_central_force(axis_world * pd_force)
			if anchor_b != null and is_instance_valid(anchor_b):
				anchor_b.apply_central_force(-axis_world * pd_force)
			else:
				chassis.apply_central_force(-axis_world * pd_force)

			SuspensionMeshBuilder.update_telescopic_piston(pvis, clampf(cur_ext, 0.0, max_stroke), float(pa.get("base_rod_y", 0.08)))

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
			var dedicated_brk: float = wheel_brake_torques[idx] if idx < wheel_brake_torques.size() else 0.0
			if dedicated_brk > 0.0:
				joint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
				joint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, 0.0)
				joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, dedicated_brk * grip_scale)
			elif has_engine and is_driven and avg_wheel_spd > 1.5:
				# Freno motor / caja de cambios por defecto: frena suavemente según diferencia de RPM y motor, sin bloquear a 0
				var engine_brk: float = clampf(base_torque * 0.35 * clampf(avg_wheel_spd / 15.0, 0.0, 1.0), 0.0, 95.0)
				joint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
				joint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, 0.0)
				joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, engine_brk * grip_scale)
			else:
				_set_motor_active(joint, false)
		elif (throttle_abs > 0.05 or (skid_steering_enabled and absf(volante) > 0.05)) and has_engine and is_driven and not is_transmission_broken:
			joint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
			var w_target: float = dynamic_target_vel
			if skid_steering_enabled and idx < wheel_bodies.size() and is_instance_valid(wheel_bodies[idx]):
				var w_local_x: float = chassis.to_local(wheel_bodies[idx].global_position).x if chassis.is_inside_tree() else wheel_bodies[idx].position.x
				var diff_cmd: float = clampf(throttle + (volante * 1.1 if w_local_x < 0.0 else -volante * 1.1), -1.0, 1.0)
				w_target = eff_max_spd * maxf(rpm_progression, 0.45) * diff_cmd
			var w_impulse: float = maxf(surface_wheel_force, total_wheel_force * 0.5) if (skid_steering_enabled and throttle_abs <= 0.05) else surface_wheel_force
			joint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, w_target)
			joint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, w_impulse)
		else:
			_set_motor_active(joint, false)

	# 4.1. Retransmisión de tracción/freno a ruedas de islas conectadas por Conector de Datos (376)
	for rjoint in relay_traction_joints:
		if not is_instance_valid(rjoint):
			continue
		if brake:
			rjoint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
			rjoint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, 0.0)
			rjoint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, 1200.0 * grip_scale)
		elif throttle_abs > 0.05 and has_engine and surface_wheel_force > 0.01 and not is_transmission_broken:
			rjoint.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
			rjoint.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, dynamic_target_vel)
			rjoint.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, surface_wheel_force)
		else:
			_set_motor_active(rjoint, false)

	# 4.2. Sincronizar mangueras DATA_BUS dinámicas entre islas móviles
	for dh in dynamic_hoses:
		var ba := dh.get("body_a") as RigidBody3D
		var bb := dh.get("body_b") as RigidBody3D
		var parent_n := dh.get("parent") as Node3D
		if ba == null or bb == null or parent_n == null:
			continue
		if not is_instance_valid(ba) or not is_instance_valid(bb) or not is_instance_valid(parent_n):
			continue
		if not ba.is_inside_tree() or not bb.is_inside_tree():
			continue
		var wa: Vector3 = ba.global_transform * (dh.get("local_a", Vector3.ZERO) as Vector3)
		var wb: Vector3 = bb.global_transform * (dh.get("local_b", Vector3.ZERO) as Vector3)
		var la: Vector3 = dh.get("last_a", Vector3.INF)
		var lb: Vector3 = dh.get("last_b", Vector3.INF)
		if wa.distance_squared_to(la) > 0.0025 or wb.distance_squared_to(lb) > 0.0025:
			var old_n := dh.get("node") as Node3D
			if old_n != null and is_instance_valid(old_n):
				old_n.queue_free()
			var new_n := HoseMeshBuilder.build_hose_visual(wa, Vector3.UP, wb, Vector3.UP, int(dh.get("port_type", 6)))
			new_n.name = "DataBridgeHose"
			parent_n.add_child(new_n)
			dh["node"] = new_n
			dh["last_a"] = wa
			dh["last_b"] = wb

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
