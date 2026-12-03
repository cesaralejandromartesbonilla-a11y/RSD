## harness_collector.gd
## Módulo Recopilador de Telemetría Continua para el Arnés de Validación Física Empírica.
##
## Muestrea frame a frame en _physics_process (60 Hz) el comportamiento dinámico real del vehículo:
## velocidad lineal, aceleración longitudinal, ángulos de actitud (roll/pitch/yaw),
## RPM del motor, torque articular aplicado y deslizamiento de neumáticos (slip ratio).

class_name HarnessCollector
extends Node

const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")

signal telemetry_updated(latest_sample: HarnessContracts.TelemetrySample)
signal rollover_warning(roll_deg: float)
signal abnormal_slip_detected(slip_ratio: float)

@export var max_samples_retained: int = 600 # 10 segundos a 60 Hz

var is_collecting: bool = false
var target_chassis: RigidBody3D = null
var target_drive_controller: Node = null # DriveController si existe

var samples: Array[HarnessContracts.TelemetrySample] = []

# Métricas agregadas y picos del ensayo actual
var initial_position: Vector3 = Vector3.ZERO
var total_distance_m: float = 0.0
var final_speed_ms: float = 0.0
var peak_speed_ms: float = 0.0
var peak_acceleration_ms2: float = 0.0
var max_roll_deg: float = 0.0
var max_pitch_deg: float = 0.0
var peak_torque_nm: float = 0.0
var peak_gear_stress: float = 0.0
var detected_gear_ratio: float = 1.0

var _slip_accumulator: float = 0.0
var _slip_sample_count: int = 0
var _prev_speed: float = 0.0
var _start_timestamp_sec: float = 0.0

func _ready() -> void:
	reset_collector()

func reset_collector() -> void:
	is_collecting = false
	target_chassis = null
	target_drive_controller = null
	samples.clear()
	initial_position = Vector3.ZERO
	total_distance_m = 0.0
	final_speed_ms = 0.0
	peak_speed_ms = 0.0
	peak_acceleration_ms2 = 0.0
	max_roll_deg = 0.0
	max_pitch_deg = 0.0
	peak_torque_nm = 0.0
	peak_gear_stress = 0.0
	detected_gear_ratio = 1.0
	_slip_accumulator = 0.0
	_slip_sample_count = 0
	_prev_speed = 0.0
	_start_timestamp_sec = 0.0

## Inicia la recopilación de datos para un chasis específico
func start_collection(chassis: RigidBody3D, drive_ctrl: Node = null) -> void:
	reset_collector()
	target_chassis = chassis
	target_drive_controller = drive_ctrl
	if target_chassis != null and is_instance_valid(target_chassis):
		initial_position = target_chassis.global_position if target_chassis.is_inside_tree() else target_chassis.position
	_start_timestamp_sec = Time.get_ticks_msec() / 1000.0
	is_collecting = true

## Detiene la recopilación y retorna un diccionario resumen
func stop_collection() -> Dictionary:
	is_collecting = false
	return get_summary_metrics()

func _physics_process(delta: float) -> void:
	if not is_collecting or target_chassis == null or not is_instance_valid(target_chassis):
		return

	var now_sec: float = (Time.get_ticks_msec() / 1000.0) - _start_timestamp_sec
	var pos := target_chassis.global_position if target_chassis.is_inside_tree() else target_chassis.position
	var vel := target_chassis.linear_velocity
	var speed := vel.length()

	# Aceleración longitudinal aproximada
	var accel: float = (speed - _prev_speed) / maxf(delta, 0.0001)
	_prev_speed = speed

	# Actitud angular (Roll, Pitch, Yaw)
	var rot := target_chassis.rotation
	var roll := absf(rad_to_deg(rot.z))
	var pitch := absf(rad_to_deg(rot.x))
	var yaw := rad_to_deg(rot.y)

	# Datos de Tren Motriz / DriveController
	var rpm: float = 0.0
	var torque: float = 0.0
	var slip: float = 0.0
	var gear_stress: float = 0.0

	if target_drive_controller != null and is_instance_valid(target_drive_controller):
		rpm = float(target_drive_controller.get("current_rpm"))
		torque = float(target_drive_controller.get("current_torque"))
		
		# Extraer relación de transmisión si existe powertrain_result
		var pt_res = target_drive_controller.get("powertrain_result")
		if pt_res != null:
			detected_gear_ratio = float(pt_res.get("total_ratio"))
		
		# Deslizamiento de ruedas (slip ratio)
		var wheels: Array = target_drive_controller.get("wheel_bodies") if "wheel_bodies" in target_drive_controller else []
		if not wheels.is_empty():
			var avg_wheel_spd := 0.0
			var valid_wheels := 0
			for w: Variant in wheels:
				var wb := w as RigidBody3D
				if wb != null and is_instance_valid(wb):
					avg_wheel_spd += wb.angular_velocity.length()
					valid_wheels += 1
			if valid_wheels > 0:
				avg_wheel_spd /= float(valid_wheels)
				# slip ratio: diferencia entre velocidad lineal y velocidad tangencial de rueda
				slip = clampf(absf(avg_wheel_spd * 0.5 - speed) / maxf(speed, 2.0), 0.0, 1.0)

		# Estrés de engranajes: par respecto al par motor nominal
		var max_torque: float = float(target_drive_controller.get("max_wheel_torque"))
		if max_torque > 0.0:
			gear_stress = clampf(torque / max_torque, 0.0, 1.5)

	# Actualizar acumuladores y picos
	final_speed_ms = speed
	peak_speed_ms = maxf(peak_speed_ms, speed)
	peak_acceleration_ms2 = maxf(peak_acceleration_ms2, accel)
	max_roll_deg = maxf(max_roll_deg, roll)
	max_pitch_deg = maxf(max_pitch_deg, pitch)
	peak_torque_nm = maxf(peak_torque_nm, torque)
	peak_gear_stress = maxf(peak_gear_stress, gear_stress)
	total_distance_m = initial_position.distance_to(pos)

	_slip_accumulator += slip
	_slip_sample_count += 1

	# Construir muestra
	var sample := HarnessContracts.TelemetrySample.new()
	sample.timestamp_sec = now_sec
	sample.position = pos
	sample.linear_velocity = vel
	sample.speed_ms = speed
	sample.acceleration_ms2 = accel
	sample.roll_deg = roll
	sample.pitch_deg = pitch
	sample.yaw_deg = yaw
	sample.engine_rpm = rpm
	sample.applied_torque_nm = torque
	sample.effective_gear_ratio = detected_gear_ratio
	sample.wheel_slip_ratio = slip
	sample.gear_stress_ratio = gear_stress

	if samples.size() < max_samples_retained:
		samples.append(sample)

	telemetry_updated.emit(sample)

	# Alertas inmediatas
	if roll > 25.0:
		rollover_warning.emit(roll)
	if slip > 0.7:
		abnormal_slip_detected.emit(slip)

## Retorna un diccionario con las métricas consolidadas
func get_summary_metrics() -> Dictionary:
	var avg_slip := (_slip_accumulator / float(_slip_sample_count)) if _slip_sample_count > 0 else 0.0
	return {
		"initial_position": initial_position,
		"final_distance_m": total_distance_m,
		"final_speed_ms": final_speed_ms,
		"peak_speed_ms": peak_speed_ms,
		"peak_acceleration_ms2": peak_acceleration_ms2,
		"max_roll_deg": max_roll_deg,
		"max_pitch_deg": max_pitch_deg,
		"peak_torque_nm": peak_torque_nm,
		"avg_wheel_slip": avg_slip,
		"peak_gear_stress": peak_gear_stress,
		"detected_gear_ratio": detected_gear_ratio,
		"sample_count": samples.size()
	}

## Construye un HarnessResult completo a partir de las métricas recopiladas
func build_harness_result(
	profile: HarnessContracts.TestProfile,
	verdict: HarnessContracts.TestVerdict,
	event_desc: String,
	summary: String,
	explanation: String,
	recommendation: String = "",
	timings: HarnessContracts.TimingBreakdown = null
) -> HarnessContracts.HarnessResult:
	var res := HarnessContracts.HarnessResult.new()
	res.profile = profile
	res.verdict = verdict
	res.event_description = event_desc
	res.verdict_summary = summary
	res.physical_explanation = explanation
	res.physical_recommendation = recommendation
	res.timings = timings if timings != null else HarnessContracts.TimingBreakdown.new()

	var metrics := get_summary_metrics()
	res.final_speed_ms = metrics["final_speed_ms"]
	res.peak_speed_ms = metrics["peak_speed_ms"]
	res.final_distance_m = metrics["final_distance_m"]
	res.max_roll_deg = metrics["max_roll_deg"]
	res.max_pitch_deg = metrics["max_pitch_deg"]
	res.peak_torque_nm = metrics["peak_torque_nm"]
	res.avg_wheel_slip = metrics["avg_wheel_slip"]
	res.peak_gear_stress = metrics["peak_gear_stress"]
	res.gear_ratio_detected = metrics["detected_gear_ratio"]

	return res
