## altitude_sensor_provider.gd — T5 · PART_SENSOR_ALTITUDE (396)
##
## Publica la altura sobre el suelo, en metros.
##
## Fuente de altura (por orden):
##   1. `state.altitude`  — si el backend algún día lo inyecta, manda.
##   2. Raycast vertical hacia abajo desde la posición de montaje, usando la
##      API de ForceProvider (`raycast_mount`), que ya excluye el chasis.
##   3. Altura sobre el plano y=0 (`state.position.y` o la posición del chasis)
##      si el raycast no tiene mundo físico (tests headless, fuera de árbol).
##   4. Última altura conocida, con decaimiento gradual hacia 0 en ausencia de
##      todo lo anterior (evita que la señal se congele si el vehículo sale
##      del espacio físico).
##
## LIMITACIÓN DOCUMENTADA: en este backend (Arcade/raycast) el `state` de
## DriveController NO contiene altura. La altura publicada es la distancia real
## al primer colisionador bajo el bloque, no la altitud absoluta del mundo. Sobre
## terreno plano y a nivel ambas coinciden; en pendientes o sobre rampas la
## primera sigue al suelo, que es lo que un hover/altímetro de HUD necesita.
##
## Nombre de salida: meta `output`/`input_a` del PartConfig o
## `signal_output_name` del chasis; por defecto "altitude".
## `max_dist` del raycast: meta `signal_altitude_range` del chasis (por defecto
## 50 m).

extends "res://driving/blocks/logic/logic_provider_base.gd"

const DEFAULT_SIGNAL_NAME := "altitude"
const DEFAULT_MAX_DIST := 50.0
const DOWN := Vector3(0.0, -1.0, 0.0)
## Caída máxima por segundo cuando no hay ninguna fuente de altura.
const FALLBACK_DECAY := 2.0

var _last_value: float = 0.0
var _max_dist: float = DEFAULT_MAX_DIST
## Fuente usada en el último muestreo: útil para depurar y para el HUD.
var _source: String = "none"

func get_provider_id() -> String:
	return "t5_sensor_altitude"

func setup(ctx: Dictionary) -> void:
	_bind_io(ctx, "", "", DEFAULT_SIGNAL_NAME)
	_max_dist = _resolve_max_dist()

func apply(delta: float, state: Dictionary) -> void:
	_last_value = _sample_height(delta, state)
	publish(_last_value)

func get_telemetry() -> Dictionary:
	return {"value": _last_value}

## de dónde salió el último valor: "state", "raycast", "position", "decay".
func get_altitude_source() -> String:
	return _source

# ─── Internos ──────────────────────────────────────────────────────────────

func _sample_height(delta: float, state: Dictionary) -> float:
	if state.has("altitude"):
		_source = "state"
		return float(state["altitude"])

	var hit: Dictionary = raycast_mount(DOWN, _max_dist)
	if not hit.is_empty():
		var from: Vector3 = chassis.global_transform * local_pos
		_source = "raycast"
		return clampf(from.distance_to(hit.get("position", from)), 0.0, _max_dist)

	var pos: Variant = _resolve_position(state)
	if pos != null:
		_source = "position"
		return maxf(float(pos.y), 0.0)

	_source = "decay"
	return maxf(_last_value - FALLBACK_DECAY * delta, 0.0)

## Altura de referencia sin física: `state.position` (Vector3/Array) o el chasis.
func _resolve_position(state: Dictionary):
	if state.has("position"):
		var raw = state["position"]
		if raw is Vector3:
			return raw
		if raw is Array and (raw as Array).size() >= 3:
			var a := raw as Array
			return Vector3(float(a[0]), float(a[1]), float(a[2]))
	if chassis != null and is_instance_valid(chassis):
		return chassis.global_position if chassis.is_inside_tree() else chassis.position
	return null

func _resolve_max_dist() -> float:
	var raw := _meta_string(chassis, "signal_altitude_range")
	if raw.is_empty():
		return DEFAULT_MAX_DIST
	var v := float(raw)
	return v if v > 0.0 else DEFAULT_MAX_DIST

# El contrato de T5 acepta `input_a` como nombre de salida en sensores.
func _resolve_name(role: String, fallback: String) -> String:
	if role == "output":
		var alias := _meta_string(config, "input_a")
		if alias.is_empty():
			alias = _meta_string(chassis, "signal_input_a_name")
		if not alias.is_empty():
			return alias
	return super._resolve_name(role, fallback)
