## drive_controller.gd
## Orquestador modular de conducción en RSD.
## Coordina entrada, combustible, RPM/curvas, superficie, aerodinámica, telemetría
## y delega:
##   • Física de dirección/tracción → DriveBackend (SimDriveBackend hoy; Arcade en Obj. 2)
##   • Utilidades de ruedas/motores → DriveWheelUtils
##   • Visuales/pistones/mangueras  → DriveVisualSync
##   • Fatiga y rotura de engranajes → DriveTransmissionWear

class_name DriveController
extends Node

const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const PartData = preload("res://core/part_data.gd")
const InputSystem = preload("res://core/input_system.gd")
const FluidStats = preload("res://core/fluid_stats.gd")
const SurfaceDetector = preload("res://driving/surface_material_detector.gd")
const DriveWheelUtils = preload("res://driving/drive_wheel_utils.gd")
const DriveBackend = preload("res://driving/backends/drive_backend.gd")
const SimDriveBackend = preload("res://driving/backends/sim_drive_backend.gd")
const DriveVisualSync = preload("res://driving/drive_visual_sync.gd")
const DriveTransmissionWear = preload("res://driving/drive_transmission_wear.gd")
const WaterVolume = preload("res://water/water_volume.gd")
const WaterForces = preload("res://water/water_forces.gd")
const WaterSplashFx = preload("res://water/water_splash_fx.gd")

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
var backend: DriveBackend = null

# Tren Motriz y Engranajes
var powertrain_result: PowertrainSolver.PowertrainResult = null
var gear_rotators: Array[Dictionary] = []
var piston_animators: Array[Dictionary] = []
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

## Bloques de fuerza registrados por BlockRegistry (jets, hover, alas...).
## Vacío por defecto: el vehículo se comporta exactamente como antes.
var block_providers: Array = []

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
## Par de control de los bloques aero (388..390) en el último tick (A4).
## Se reporta APARTE del drag/downforce global de FluidStats: son capas
## distintas (control vs fuerza) y no se suman dos veces.
var aero_block_control_nm: float = 0.0

## Telemetría hidrodinámica del último tick (Agua F2).
var water_drag_newtons: float = 0.0
## Estado de agua para el HUD y para el reinicio por zona peligrosa (F4).
var water_is_dangerous: bool = false
var water_telemetry_display: String = ""
## Estado del tick anterior: detecta el cruce <=0 → >0 para la salpicadura.
var _was_underwater: bool = false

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
var wear_enabled: bool = true
var _wear := DriveTransmissionWear.new()
var is_transmission_broken: bool = false
var broken_summary: String = ""

func _ready() -> void:
	if backend == null:
		backend = SimDriveBackend.new()
	if motor_curve == null:
		motor_curve = DriveWheelUtils.create_default_motor_curve()
	if traction_curve == null:
		traction_curve = DriveWheelUtils.create_default_traction_curve()
	backend.on_ready({
		"traction_joints": traction_joints,
		"steer_joints": steer_joints,
		"max_steer_angle_deg": max_steer_angle_deg,
		"chassis": chassis,
		"wheel_bodies": wheel_bodies,
	})

func set_backend(new_backend: DriveBackend) -> void:
	backend = new_backend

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
	if backend == null:
		backend = SimDriveBackend.new()

	_wear.reset()
	is_transmission_broken = false
	broken_summary = ""
	input_bus = p_input_bus as InputSystem.InputBus if p_input_bus is InputSystem.InputBus else null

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
		engine_power = float(p_powertrain_or_torque)
		has_engine = bool(p_rotators_or_has_engine)
		has_wheels = p_has_engine
		powertrain_result = null
		gear_rotators.clear()

	gear_ratio_display = _format_ratio_display()
	if motor_curve == null:
		motor_curve = DriveWheelUtils.create_default_motor_curve()
	if traction_curve == null:
		traction_curve = DriveWheelUtils.create_default_traction_curve()

func _break_gear(gear_cfg: PartConfig, t_gear: float, t_limit: float) -> void:
	_wear._break_gear(gear_cfg, t_gear, t_limit, powertrain_result, gear_rotators, traction_joints, chassis, self)
	is_transmission_broken = _wear.is_broken
	broken_summary = _wear.broken_summary
	gear_ratio_display = _wear.broken_ratio_display
	power_band_desc = broken_summary

func _format_ratio_display() -> String:
	if powertrain_result == null:
		return "1.0 : 1 (Directa)"
	if powertrain_result.powered_wheel_indices.is_empty():
		return "⚠️ Ruedas desconectadas (sin tracción)"
	var r: float = powertrain_result.total_ratio
	if is_equal_approx(r, 1.0):
		return "1.0 : 1 (Directa)"
	return ("%.1f : 1 (Reducción)" % r) if r > 1.05 else ("%.2f : 1 (Overdrive)" % r)

func set_piston_animators(list: Array[Dictionary]) -> void: piston_animators = list
func set_chain_visuals(list: Array[Node3D]) -> void: chain_visuals = list
func set_suspension_animators(list: Array[Dictionary]) -> void: suspension_animators = list
func set_wheel_brake_torques(torques: Array[float]) -> void: wheel_brake_torques = torques
func set_piston_actuators(list: Array[Dictionary]) -> void: piston_actuators = list
func set_relay_traction_joints(list: Array[HingeJoint3D]) -> void: relay_traction_joints = list
func set_relay_steer_joints(list: Array[HingeJoint3D]) -> void: relay_steer_joints = list
func set_dynamic_hoses(list: Array[Dictionary]) -> void: dynamic_hoses = list
func set_audio_synth(synth: Node) -> void: audio_synth = synth
func set_block_providers(list: Array) -> void: block_providers = list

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

func _read_inputs(delta: float) -> Dictionary:
	if input_bus != null:
		input_bus.update(delta)
		var spd_src = input_bus.sources.get("sensor_speed", null)
		if spd_src != null and spd_src.has_method("set_speed"):
			spd_src.set_speed(speed_kmh)
		var alt_src = input_bus.sources.get("sensor_alt", null)
		if alt_src != null and alt_src.has_method("set_altitude"):
			alt_src.set_altitude(chassis.global_position.y if chassis.is_inside_tree() else chassis.position.y)

	var volante: float = 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"): volante -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"): volante += 1.0
	var throttle: float = 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"): throttle += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"): throttle -= 1.0
	var brake: bool = Input.is_physical_key_pressed(KEY_SPACE) or Input.is_action_pressed("ui_select")

	if input_bus != null:
		for w in input_bus.wires:
			if w.target_port == "throttle":
				throttle = input_bus.get_port_scalar(w.target_pos, "throttle")
				break
		for w in input_bus.wires:
			if w.target_port == "brake" and input_bus.get_port_scalar(w.target_pos, "brake") > 0.5:
				brake = true
				break

	if control_override_active:
		volante = override_steer
		throttle = override_throttle
		brake = override_brake
	return { "steer": volante, "throttle": throttle, "brake": brake }

func _consume_fuel(throttle: float, delta: float) -> float:
	engine_stalled = false
	if not (fuel_consumption_enabled and has_combustion_engine and has_engine):
		return throttle
	if get_total_fuel_liters() <= 0.0001:
		engine_stalled = true
		return 0.0
	var burn_req: float = (0.25 + 1.5 * absf(throttle)) * delta
	for cl in fuel_clusters:
		if burn_req <= 0.00001:
			break
		if cl != null and float(cl.current_liters) > 0.0:
			var take: float = minf(burn_req, float(cl.current_liters))
			if cl.consume(take):
				burn_req -= take
	return throttle

func _physics_process(delta: float) -> void:
	if chassis == null or not is_instance_valid(chassis):
		return
	if backend == null:
		backend = SimDriveBackend.new()

	var inp := _read_inputs(delta)
	var volante: float = inp["steer"]
	var throttle: float = _consume_fuel(inp["throttle"], delta)
	var brake: bool = inp["brake"]
	var throttle_abs: float = absf(throttle)

	# 1. Dirección (con canal opcional steer_scale de PART_STEER_SQUEEZER 393)
	var b_chassis_pre: Basis = chassis.global_transform.basis if chassis.is_inside_tree() else chassis.transform.basis
	var fwd_speed_pre: float = absf(chassis.linear_velocity.dot(-b_chassis_pre.z))
	var steer_scale: float = 1.0
	if not block_providers.is_empty():
		for prov in block_providers:
			if prov != null and prov.has_method("get_steer_scale"):
				steer_scale = minf(steer_scale, float(prov.get_steer_scale(fwd_speed_pre)))
	var steer_res := backend.apply_steering(volante, steer_joints, relay_steer_joints, input_bus, {
		"steer_speed": steer_speed,
		"auto_center": auto_center,
		"return_speed": return_speed,
		"steer_force": steer_force,
		"steer_scale": steer_scale,
	})
	steer_angle_display = steer_res.get("display", steer_angle_display)

	# 2. RPM, velocidad y visuales de tren motriz
	var avg_wheel_spd: float = (
		float(backend.get("avg_wheel_omega"))
		if (backend.get_backend_id() == "arcade" and "avg_wheel_omega" in backend)
		else DriveWheelUtils.get_average_wheel_speed(wheel_bodies)
	)
	var b_chassis: Basis = chassis.global_transform.basis if chassis.is_inside_tree() else chassis.transform.basis
	var fwd_speed: float = chassis.linear_velocity.dot(-b_chassis.z)
	speed_kmh = absf(chassis.linear_velocity.length()) * 3.6
	var final_ratio: float = powertrain_result.total_ratio if powertrain_result != null else 1.0
	var target_rpm: float = 0.0 if engine_stalled else (800.0 + (throttle_abs * 2400.0))
	target_rpm = maxf(target_rpm, (avg_wheel_spd / TAU) * 60.0 * final_ratio)
	current_rpm = lerpf(current_rpm, target_rpm, delta * motor_inertia_rate)

	crank_angle_rad = DriveVisualSync.update_powertrain_visuals(
		delta, current_rpm, crank_angle_rad, throttle, fwd_speed,
		gear_rotators, chain_visuals, piston_animators, suspension_animators, chassis, audio_synth
	)
	DriveVisualSync.update_piston_actuators(delta, piston_actuators, chassis, piston_override_cmd, control_override_active)

	# 3. Curvas de par, agarre y fatiga de transmisión
	var rpm_factor: float = clampf((current_rpm - 800.0) / 2400.0, 0.0, 1.0)
	if throttle_abs > 0.05:
		rpm_factor = maxf(rpm_factor, 0.15)
	var motor_factor: float = motor_curve.sample_baked(rpm_factor) if motor_curve != null else 1.0
	power_band_desc = "Arranque (Bajas RPM)" if rpm_factor < 0.25 else ("Régimen Óptimo (Par Máximo)" if rpm_factor <= 0.75 else "Corte (Altas RPM)")

	var slip_ratio: float = DriveWheelUtils.compute_slip_ratio(avg_wheel_spd, 0.5, fwd_speed)
	var grip_factor: float = traction_curve.sample_baked(slip_ratio) if traction_curve != null else 1.0
	var is_arcade: bool = (backend.get_backend_id() == "arcade")
	var is_disconnected: bool = (not is_arcade and powertrain_result != null and powertrain_result.powered_wheel_indices.is_empty())
	if is_disconnected:
		power_band_desc = "Sin tracción mecánica"
		gear_ratio_display = "⚠️ Ruedas desconectadas (sin tracción)"

	var base_torque: float = 0.0 if is_disconnected else (powertrain_result.total_torque if powertrain_result != null else engine_power)
	if is_arcade and has_engine and base_torque <= 0.0:
		base_torque = maxf(engine_power, 250.0)
	current_torque = base_torque * motor_factor * grip_factor
	var total_wheel_force: float = clampf(current_torque, 0.0, max_wheel_torque)

	if wear_enabled and _wear.step(delta, throttle_abs, has_engine, powertrain_result, gear_rotators, traction_joints, chassis, self):
		is_transmission_broken = true
		broken_summary = _wear.broken_summary
		gear_ratio_display = _wear.broken_ratio_display
		power_band_desc = broken_summary
	if is_transmission_broken:
		is_disconnected = true
		gear_ratio_display = "💥 ¡ROTURA DE TRANSMISIÓN!"
		power_band_desc = broken_summary
		current_torque = 0.0
		total_wheel_force = 0.0

	var eff_max_spd: float = (powertrain_result.max_wheel_speed if (powertrain_result != null and powertrain_result.max_wheel_speed > 0.0) else max_wheel_speed)
	var rpm_progression: float = clampf(current_rpm / 3200.0, 0.25, 1.0)
	var dynamic_target_vel: float = eff_max_spd * rpm_progression * throttle if not is_disconnected else 0.0

	# 4. Superficie y rodadura
	if chassis.is_inside_tree() and not wheel_bodies.is_empty():
		var surf_info := SurfaceDetector.aggregate_vehicle_surface(wheel_bodies, chassis)
		surface_telemetry_display = surf_info["display"]
		if surf_info["grounded"]:
			current_surface_mu = surf_info["avg_mu"]
			current_surface_crr = surf_info["avg_crr"]
			current_surface_type = surf_info["dominant_type"]
			DriveWheelUtils.apply_rolling_resistance(chassis, current_surface_crr)

	var grip_scale: float = clampf(current_surface_mu / 1.05, 0.25, 1.15)
	backend.apply_traction_and_brakes({
		"delta": delta,
		"chassis": chassis, "traction_joints": traction_joints,
		"relay_traction_joints": relay_traction_joints, "wheel_bodies": wheel_bodies,
		"wheel_brake_torques": wheel_brake_torques, "powertrain_result": powertrain_result,
		"throttle": throttle, "steer": volante, "brake": brake,
		"has_engine": has_engine, "is_transmission_broken": is_transmission_broken,
		"skid_steering_enabled": skid_steering_enabled, "avg_wheel_spd": avg_wheel_spd,
		"base_torque": base_torque, "total_wheel_force": total_wheel_force,
		"grip_scale": grip_scale, "surface_wheel_force": total_wheel_force * grip_scale,
		"eff_max_spd": eff_max_spd, "rpm_progression": rpm_progression,
		"dynamic_target_vel": dynamic_target_vel,
	})
	if backend.get_backend_id() == "arcade" and "dominant_surface_display" in backend:
		current_surface_mu = float(backend.get("dominant_surface_mu"))
		current_surface_crr = float(backend.get("dominant_surface_crr"))
		current_surface_type = str(backend.get("dominant_surface_type"))
		surface_telemetry_display = str(backend.get("dominant_surface_display"))
	DriveVisualSync.update_dynamic_hoses(dynamic_hoses)

	# 5. Aerodinámica
	if fluid_stats != null and is_instance_valid(chassis):
		var local_vel: Vector3 = b_chassis.inverse() * chassis.linear_velocity
		var aero: Dictionary = fluid_stats.compute_aero_forces(local_vel)
		var drag_global: Vector3 = b_chassis * (aero.get("drag_force", Vector3.ZERO) as Vector3)
		var down_global: Vector3 = b_chassis * (aero.get("downforce", Vector3.ZERO) as Vector3)
		if drag_global.length_squared() > 0.01:
			chassis.apply_central_force(drag_global)
		if down_global.length_squared() > 0.01:
			chassis.apply_central_force(down_global)
		aero_drag_newtons = aero.get("aerodynamic_drag_newtons", 0.0)
		aero_downforce_newtons = aero.get("downforce_newtons", 0.0)
		aero_telemetry_display = "💨 Drag: %.0f N | Down: %.0f N" % [aero_drag_newtons, aero_downforce_newtons]

	# 5.5. Flotabilidad base y arrastre hidrodinámico parametrizado (Agua F2).
	#      El arrastre sale de `WaterProfile` (lineal + cuadrático, con ejes
	#      longitudinal/lateral/vertical) y se calcula sobre la velocidad
	#      RELATIVA a la corriente: sin motor, el vehículo deriva hacia
	#      `current_velocity`. Los flotadores 387 siguen sumando aparte.
	#      Agua F4: al cruzar la lámina de arriba a abajo se dispara una
	#      salpicadura, y la telemetría marca agua peligrosa para el HUD.
	water_drag_newtons = 0.0
	water_is_dangerous = false
	water_telemetry_display = ""
	var had_water: bool = false
	if chassis.is_inside_tree():
		var water_vol = WaterVolume.find_for(chassis)
		if water_vol != null:
			had_water = true
			var wq = water_vol.query_at(chassis.global_position)
			var under: bool = wq.is_underwater
			if WaterSplashFx.should_splash(_was_underwater, under):
				var horizontal_speed: float = Vector2(chassis.linear_velocity.x, chassis.linear_velocity.z).length()
				var strength: float = WaterSplashFx.strength_for(chassis.linear_velocity.y, horizontal_speed)
				var surface_point := Vector3(chassis.global_position.x, wq.surface_y, chassis.global_position.z)
				_spawn_splash(surface_point, strength)
			_was_underwater = under
			if under:
				var sub_frac: float = WaterForces.submersion_fraction(wq.depth)
				# Empuje de Arquímedes base suave (un coche normal flota/amortigua
				# sin atravesar el agua como un fantasma; los flotadores 387 suman encima).
				var buoy_f: float = chassis.mass * 9.81 * sub_frac * 1.15
				chassis.apply_central_force(Vector3.UP * buoy_f)
				# Inclinación física siguiendo la normal de la ola (F3 perceptible)
				if water_vol.profile != null and water_vol.profile.waves_enabled:
					var tilt_axis: Vector3 = b_chassis.y.normalized().cross(wq.surface_normal)
					if tilt_axis.length_squared() > 0.0001:
						var wave_torque: Vector3 = tilt_axis * (chassis.mass * 6.5 * sub_frac)
						chassis.apply_torque(wave_torque)
				var drag_accel: Vector3 = WaterForces.compute_acceleration(
					chassis.linear_velocity, b_chassis, wq.current, sub_frac, water_vol.profile
				)
				if drag_accel.length_squared() > 0.000001:
					chassis.apply_central_force(drag_accel * chassis.mass)
					water_drag_newtons = drag_accel.length() * chassis.mass
				water_is_dangerous = wq.is_dangerous
				water_telemetry_display = "🌊 Agua | Drag %.0f N" % water_drag_newtons
				if water_is_dangerous:
					water_telemetry_display += " | ⚠️ PELIGRO"
	if not had_water:
		_was_underwater = false

	# 6. Bloques de fuerza (jets, hover, alas, gyro...). Vacío si ningún
	#    track registró providers: coste cero para los vehículos actuales.
	if not block_providers.is_empty() and is_instance_valid(chassis):
		var block_state := {
			"delta": delta,
			"speed": fwd_speed,
			"speed_abs": absf(fwd_speed),
			"velocity": chassis.linear_velocity,
			"up": b_chassis.y,
			"forward": -b_chassis.z,
			"throttle": throttle,
			"steer": volante,
			"brake": brake,
		}
		aero_block_control_nm = 0.0
		for prov in block_providers:
			if prov != null:
				prov.apply(delta, block_state)
				if prov.has_method("get_provider_id") and str(prov.get_provider_id()).begins_with("aero_"):
					var aero_tele: Dictionary = prov.get_telemetry()
					aero_block_control_nm += absf(float(aero_tele.get("torque_nm", 0.0)))
		# Coherencia A4: separar drag/downforce global (FluidStats) del par de
		# control de los bloques aero; se muestra todo en la misma línea.
		if fluid_stats != null:
			aero_telemetry_display = "💨 Drag: %.0f N | Down: %.0f N" % [aero_drag_newtons, aero_downforce_newtons]
			if aero_block_control_nm > 0.5:
				aero_telemetry_display += " | Ctrl: %.0f Nm" % aero_block_control_nm

# ─── Presentación de agua (Agua F4) ────────────────────────────────────────

## Lanza la salpicadura de entrada al agua.
## Se cuelga del padre del chasis (el vehículo) para que el efecto no viaje
## pegado al cuerpo, y se autolibera tras `WaterSplashFx.EFFECT_LIFETIME`.
func _spawn_splash(world_pos: Vector3, strength: float) -> void:
	if chassis == null or not chassis.is_inside_tree():
		return
	var parent: Node = chassis.get_parent()
	if parent == null or not parent.is_inside_tree():
		var tree := chassis.get_tree()
		parent = tree.current_scene if tree != null else null
	WaterSplashFx.spawn(parent, world_pos, strength)
