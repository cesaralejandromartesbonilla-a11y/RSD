## goal_area_3d.gd
## Sensor Area3D de meta y detección empírica de llegada para el Arnés de Validación Física.
##
## Detecta el cruce del chasis o cuerpo principal del vehículo, captura la telemetría en el
## momento exacto de cruce (velocidad de impacto, roll, pitch) y emite señal con los datos.

class_name GoalArea3D
extends Area3D

signal goal_entered(body: Node3D, data: Dictionary)

@export var target_body: Node3D = null
@export var is_armed: bool = true

var has_triggered: bool = false
var trigger_timestamp_sec: float = 0.0
var entry_data: Dictionary = {}

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func arm(p_target_body: Node3D = null) -> void:
	target_body = p_target_body
	is_armed = true
	has_triggered = false
	entry_data.clear()

func disarm() -> void:
	is_armed = false

func reset_sensor() -> void:
	has_triggered = false
	entry_data.clear()

func _on_body_entered(body: Node3D) -> void:
	if not is_armed or has_triggered:
		return

	# Si se especificó un sujeto específico, ignorar otros cuerpos (e.g. ruedas o piezas desprendidas)
	if target_body != null:
		var matches := false
		if body == target_body:
			matches = true
		elif target_body.is_ancestor_of(body):
			matches = true
		elif body is RigidBody3D and body.name == "Chassis":
			matches = true
		if not matches:
			return

	has_triggered = true
	trigger_timestamp_sec = Time.get_ticks_msec() / 1000.0

	var speed := 0.0
	var vel := Vector3.ZERO
	var roll := 0.0
	var pitch := 0.0

	if body is RigidBody3D:
		var rb := body as RigidBody3D
		vel = rb.linear_velocity
		speed = vel.length()
		roll = absf(rad_to_deg(rb.rotation.z))
		pitch = absf(rad_to_deg(rb.rotation.x))
	elif body is CharacterBody3D:
		var cb := body as CharacterBody3D
		vel = cb.velocity
		speed = vel.length()
		roll = absf(rad_to_deg(cb.rotation.z))
		pitch = absf(rad_to_deg(cb.rotation.x))

	entry_data = {
		"body": body,
		"body_name": body.name,
		"speed_ms": speed,
		"velocity": vel,
		"roll_deg": roll,
		"pitch_deg": pitch,
		"entry_position": global_position,
		"timestamp_sec": trigger_timestamp_sec
	}

	goal_entered.emit(body, entry_data)
