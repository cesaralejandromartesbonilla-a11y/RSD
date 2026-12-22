## logic_and_provider.gd — T5 · PART_LOGIC_AND (397)
##
## Lee dos señales del bus y publica `a AND b` como booleano.
## "Activa" = valor numérico > 0.5 (SignalBus.DEFAULT_THRESHOLD); un bool
## publicado se coerciona a 1.0/0.0 antes del umbral.
##
## Entradas: meta `input_a` / `input_b` del PartConfig (o
## `signal_input_a_name` / `signal_input_b_name` del chasis). Defaults:
## "speed" y "angle".
## Salida: meta `output` (o `signal_output_name` del chasis); default "logic_and".
##
## No aplica fuerzas.

extends "res://driving/blocks/logic/logic_provider_base.gd"

const DEFAULT_IN_A := "speed"
const DEFAULT_IN_B := "angle"
const DEFAULT_OUT := "logic_and"

var _last_value: bool = false

func get_provider_id() -> String:
	return "t5_logic_and"

func setup(ctx: Dictionary) -> void:
	_bind_io(ctx, DEFAULT_IN_A, DEFAULT_IN_B, DEFAULT_OUT)

func apply(_delta: float, _state: Dictionary) -> void:
	_last_value = read_bool(signal_in_a) and read_bool(signal_in_b)
	publish(_last_value)

func get_telemetry() -> Dictionary:
	return {"value": _last_value}
