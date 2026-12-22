## logic_provider_base.gd — T5 · base común de sensores y compuertas
##
## Extiende ForceProvider para cumplir el contrato de Wave 0, pero NO aplica
## fuerza alguna: sólo publica señales en SignalBus.
##
## Enrutado de nombres (criterio único de T5), por orden de prioridad:
##   1. Meta del chasis (`signal_<rol>_name`, p.ej. "signal_input_a_name").
##      Lo fija el vehículo entero, útil para mapear a otras señales globales.
##   2. Meta del PartConfig (`input_a`, `input_b`, `output`). Por pieza, permite
##      varias compuertas encadenadas sin chocar de nombres.
##   3. Valor por defecto del provider concreto.
##
## Las compuertas leen señales ya publicadas en el bus y publican su resultado
## en el mismo bus. El resultado de una compuerta puede ser la entrada de otra:
## el encadenamiento usa el valor del frame anterior (ver limitaciones de
## signal_bus.gd).

extends "res://driving/blocks/force_provider.gd"

const SignalBus = preload("res://driving/blocks/logic/signal_bus.gd")

## Señal de salida ya resuelta (se fija en setup()).
var signal_out: String = ""

## Entradas ya resueltas (una sola en NOT).
var signal_in_a: String = ""
var signal_in_b: String = ""

var _bus = null

# ─── Contrato ForceProvider ────────────────────────────────────────────────

func get_provider_id() -> String:
	return "t5_base"

func apply(_delta: float, _state: Dictionary) -> void:
	pass

func get_telemetry() -> Dictionary:
	return {}

# ─── Utilidades para subclases ─────────────────────────────────────────────

## Resuelve el bus y los nombres de E/S. `def_a`/`def_b`/`def_out` son los
## nombres por defecto del provider concreto; `def_b` vacío = no hay B.
func _bind_io(ctx: Dictionary, def_a: String, def_b: String, def_out: String) -> void:
	_bus = SignalBus.resolve(ctx)
	signal_in_a = _resolve_name("input_a", def_a)
	signal_in_b = "" if def_b.is_empty() else _resolve_name("input_b", def_b)
	signal_out = _resolve_name("output", def_out)
	_on_bound()

## Hook opcional para subclases (se llama al final de _bind_io).
func _on_bound() -> void:
	pass

## Bus activo; si nadie llamó setup(), cae al bus por defecto para que
## `apply()` directo en tests siga publicando en algún sitio consistente.
func get_bus():
	if _bus == null:
		_bus = SignalBus.default_bus()
	return _bus

func publish(value) -> void:
	get_bus().publish(signal_out, value)

func read_float(signal_name: String, fallback: float = 0.0) -> float:
	return get_bus().read_float(signal_name, fallback)

func read_bool(signal_name: String, fallback: bool = false) -> bool:
	return get_bus().read_bool(signal_name, fallback)

## Nombre de señal activo en el bus para la salida de este provider.
func get_signal_name() -> String:
	return signal_out

# ─── Internos ──────────────────────────────────────────────────────────────

## Meta de chasis → meta de config → default.
func _resolve_name(role: String, fallback: String) -> String:
	var from_chassis := _meta_string(chassis, "signal_%s_name" % role)
	if not from_chassis.is_empty():
		return from_chassis
	var from_cfg := _meta_string(config, role)
	if not from_cfg.is_empty():
		return from_cfg
	return fallback

static func _meta_string(obj: Object, key: String) -> String:
	if obj == null or not is_instance_valid(obj):
		return ""
	if not obj.has_meta(key):
		return ""
	return str(obj.get_meta(key)).strip_edges()
