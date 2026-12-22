## angle_sensor_provider.gd — T5 · PART_SENSOR_ANGLE (395)
##
## Publica el ángulo (radianes) entre `state.up` y el vector UP global (0,1,0).
## 0 rad = vehículo perfectamente horizontal; π/2 = de lado; π = boca abajo.
## No aplica fuerzas.
##
## Nombre de salida: meta `output`/`input_a` del PartConfig o
## `signal_output_name` del chasis; por defecto "angle".
##
## Si `state.up` falta o es degenerado se usa `chassis.global_transform.basis.y`
## como respaldo. Si tampoco hay chasis, publica el último valor conocido
## (0.0 antes del primer muestreo).

extends "res://driving/blocks/logic/logic_provider_base.gd"

const DEFAULT_SIGNAL_NAME := "angle"
const WORLD_UP := Vector3.UP

var _last_value: float = 0.0

func get_provider_id() -> String:
	return "t5_sensor_angle"

func setup(ctx: Dictionary) -> void:
	_bind_io(ctx, "", "", DEFAULT_SIGNAL_NAME)

func apply(_delta: float, state: Dictionary) -> void:
	var up: Vector3 = _resolve_up(state)
	_last_value = _angle_from_world_up(up)
	publish(_last_value)

func get_telemetry() -> Dictionary:
	return {"value": _last_value}

# ─── Internos ──────────────────────────────────────────────────────────────

## Vector up del vehículo: state → chasis → último válido.
func _resolve_up(state: Dictionary) -> Vector3:
	var raw = state.get("up", null)
	if raw != null:
		var v := _as_vector3(raw)
		if v.length_squared() > 0.000001:
			return v.normalized()
	if chassis != null and is_instance_valid(chassis) and chassis.is_inside_tree():
		var axis: Vector3 = chassis.global_transform.basis.y
		if axis.length_squared() > 0.000001:
			return axis.normalized()
	return WORLD_UP

## Ángulo sin signo en [0, π] entre `up` y +Y global.
static func _angle_from_world_up(up: Vector3) -> float:
	var clamped := clampf(up.dot(WORLD_UP), -1.0, 1.0)
	return acos(clamped)

## `state.up` puede venir como Vector3 o como Array de 3 floats.
static func _as_vector3(raw) -> Vector3:
	if raw is Vector3:
		return raw
	if raw is Array and (raw as Array).size() >= 3:
		var a := raw as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO

# El contrato de T5 acepta `input_a` como nombre de salida en sensores.
func _resolve_name(role: String, fallback: String) -> String:
	if role == "output":
		var alias := _meta_string(config, "input_a")
		if alias.is_empty():
			alias = _meta_string(chassis, "signal_input_a_name")
		if not alias.is_empty():
			return alias
	return super._resolve_name(role, fallback)
