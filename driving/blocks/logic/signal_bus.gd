## signal_bus.gd — T5 · bus de señales compartido por vehículo
##
## Los bloques de lógica y sensores (394..399) NO aplican fuerzas: calculan
## señales y las publican aquí por nombre. Las compuertas (AND/OR/NOT) leen
## señales por nombre y publican su resultado en el mismo bus, lo que permite
## encadenar compuertas sin grafo de dependencias explícito.
##
## Resolución del bus (por orden de prioridad):
##   1. `ctx["signal_bus"]` — inyección explícita (tests, vehículos a medida).
##   2. `ctx["vehicle_root"]` — meta `_logic_signal_bus` en la raíz del vehículo.
##      Se crea perezosamente la primera vez. El bus muere con el vehículo
##      porque vive en su metadata (nada de diccionarios estáticos por instancia).
##   3. Bus por defecto del módulo — fallback para providers que se tickean sin
##      `setup()` (p.ej. tests que llaman `apply()` directamente).
##
## Formato de valores: float o bool. `read_float()` coerciona bool → 1.0/0.0 y
## `read_bool()` aplica un umbral (por defecto > 0.5), que es el criterio único
## de "señal activa" para todas las compuertas de este track.
##
## Nota de implementación: este script no declara `class_name` a propósito.
## Las factory estáticas se resuelven con `load()` sobre SELF_PATH para evitar
## depender del cache de clases globales (los tests corren con `--headless
## --script`, sin editor que lo regenere).
##
## Limitaciones conocidas:
##   • No hay orden de evaluación entre providers: si una compuerta lee una
##     señal publicada por otra compuerta en el MISMO frame, verá el valor del
##     frame anterior. El encadenamiento converge en 2-3 frames de física, que
##     es irrelevante para lógica de HUD/actuadores lentos, pero no es
##     combinacional puro.
##   • No hay tipado: publicar un String en un nombre consumido como float
##     devuelve el fallback silenciosamente.

extends RefCounted

const SELF_PATH := "res://driving/blocks/logic/signal_bus.gd"

## Clave de metadata usada en la raíz del vehículo.
const META_KEY := "_logic_signal_bus"

## Umbral por defecto para considerar una señal "activa" (true).
const DEFAULT_THRESHOLD := 0.5

static var _default_bus = null

## Valores publicados: nombre (String) → float | bool.
var _values: Dictionary = {}

# ─── Escritura ─────────────────────────────────────────────────────────────

## Publica (o sobrescribe) una señal con nombre.
func publish(signal_name: String, value) -> void:
	if signal_name.is_empty():
		return
	_values[signal_name] = value

# ─── Lectura ───────────────────────────────────────────────────────────────

func has(signal_name: String) -> bool:
	return _values.has(signal_name)

## Valor crudo publicado (float, bool) o `fallback` si no existe.
func get_value(signal_name: String, fallback = 0.0):
	if not _values.has(signal_name):
		return fallback
	return _values[signal_name]

## Lectura numérica: bool → 1.0/0.0, int → float.
func read_float(signal_name: String, fallback: float = 0.0) -> float:
	if not _values.has(signal_name):
		return fallback
	var v = _values[signal_name]
	match typeof(v):
		TYPE_BOOL:
			return 1.0 if v else 0.0
		TYPE_INT:
			return float(v)
		TYPE_FLOAT:
			return float(v)
		_:
			return fallback

## Lectura booleana por umbral: `value > threshold`.
## Si la señal no existe devuelve `fallback` tal cual (no pasa por el umbral).
func read_bool(signal_name: String, fallback: bool = false, threshold: float = DEFAULT_THRESHOLD) -> bool:
	if not _values.has(signal_name):
		return fallback
	return read_float(signal_name, 0.0) > threshold

## Copia de todas las señales (para debug/HUD; no mutar).
func snapshot() -> Dictionary:
	return _values.duplicate(true)

func clear() -> void:
	_values.clear()

# ─── Resolución estática ───────────────────────────────────────────────────

## Crea un bus nuevo sin depender del cache de clases globales.
static func create():
	return load(SELF_PATH).new()

## ¿El objeto es un bus? (duck-typing, sin class_name).
static func is_bus(obj) -> bool:
	return obj != null and is_instance_valid(obj) and obj.has_method("publish") \
		and obj.has_method("read_bool") and obj.has_method("read_float")

## Bus del vehículo: meta en la raíz o bus por defecto si no hay vehículo.
static func for_vehicle(vehicle: Object):
	if vehicle == null or not is_instance_valid(vehicle):
		return default_bus()
	if vehicle.has_meta(META_KEY):
		var existing = vehicle.get_meta(META_KEY)
		if is_bus(existing):
			return existing
	var bus = create()
	vehicle.set_meta(META_KEY, bus)
	return bus

## Resuelve el bus a partir del contexto de `setup(ctx)`.
static func resolve(ctx: Dictionary):
	var injected = ctx.get("signal_bus", null)
	if is_bus(injected):
		return injected
	return for_vehicle(ctx.get("vehicle_root", null))

## Bus global de fallback. Se crea la primera vez que se pide.
static func default_bus():
	if _default_bus == null:
		_default_bus = create()
	return _default_bus

## Descarta el bus por defecto (tests: aislamiento entre casos).
static func reset_default() -> void:
	_default_bus = null
