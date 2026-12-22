## speed_sensor_provider.gd — T5 · PART_SENSOR_SPEED (394)
##
## Lee `state.speed_abs` (m/s) y publica la señal `speed`.
## No aplica fuerzas: sólo muestrea y publica.
##
## Nombre de salida: meta `output` o `input_a` del PartConfig, o meta
## `signal_output_name` del chasis; por defecto "speed".
##
## Escalado: la señal publicada es la velocidad ABSOLUTA en m/s, sin normalizar,
## para que sea reutilizable y verificable. Un consumidor que quiera lógica
## booleana puede usar `read_bool("speed", _, threshold)`.

extends "res://driving/blocks/logic/logic_provider_base.gd"

const DEFAULT_SIGNAL_NAME := "speed"

var _last_value: float = 0.0

func get_provider_id() -> String:
	return "t5_sensor_speed"

func setup(ctx: Dictionary) -> void:
	_bind_io(ctx, "", "", DEFAULT_SIGNAL_NAME)

func apply(_delta: float, state: Dictionary) -> void:
	_last_value = absf(float(state.get("speed_abs", 0.0)))
	publish(_last_value)

func get_telemetry() -> Dictionary:
	return {"value": _last_value}

# El contrato de T5 acepta `input_a` como nombre de salida en sensores
# (sugerido en el brief). Si no hay `output`, se prueba con ese alias.
func _resolve_name(role: String, fallback: String) -> String:
	if role == "output":
		var alias := _meta_string(config, "input_a")
		if alias.is_empty():
			alias = _meta_string(chassis, "signal_input_a_name")
		if not alias.is_empty():
			return alias
	return super._resolve_name(role, fallback)
