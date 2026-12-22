## logic_not_provider.gd — T5 · PART_LOGIC_NOT (399)
##
## Lee una señal del bus y publica su negación booleana.
## "Activa" = valor numérico > 0.5 (SignalBus.DEFAULT_THRESHOLD).
##
## Entrada: meta `input_a` del PartConfig (o `signal_input_a_name` del chasis).
## Default: "speed".
## Salida: meta `output` (o `signal_output_name` del chasis); default "logic_not".
##
## Con `output` == `input_a` la compuerta se autoinvierte cada frame; no se
## bloquea, pero es una configuración sin sentido: se avisa una vez.
##
## No aplica fuerzas.

extends "res://driving/blocks/logic/logic_provider_base.gd"

const DEFAULT_IN_A := "speed"
const DEFAULT_OUT := "logic_not"

var _last_value: bool = false
var _warned_self_loop: bool = false

func get_provider_id() -> String:
	return "t5_logic_not"

func setup(ctx: Dictionary) -> void:
	_bind_io(ctx, DEFAULT_IN_A, "", DEFAULT_OUT)

func apply(_delta: float, _state: Dictionary) -> void:
	_last_value = not read_bool(signal_in_a)
	publish(_last_value)

func get_telemetry() -> Dictionary:
	return {"value": _last_value}

func _on_bound() -> void:
	if signal_in_a == signal_out and not _warned_self_loop:
		_warned_self_loop = true
		push_warning("LogicNOT: entrada y salida son la misma señal '%s'" % signal_out)
