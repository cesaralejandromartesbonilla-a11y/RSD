## input_system.gd
## Arquitectura de Entradas y Reacciones para RSD (Inspirada en Trailmakers).
## El vehículo no asume funciones implícitas: todo se gobierna por Fuentes (InputSource),
## Cables/Asignaciones (InputWire) y Puertos de entrada (InputPort).

class_name InputSystem
extends RefCounted

const PartConfig = preload("res://core/part_config.gd")
const PartData = preload("res://core/part_data.gd")

# ═══════════════════════════════════════════════════════════════════════════════
# 1. CABLE / ASIGNACIÓN (InputWire)
# ═══════════════════════════════════════════════════════════════════════════════
class InputWire:
	var source_id: String = ""          ## ID de la fuente ("steer", "throttle", "brake", etc.)
	var target_pos: Vector3i = Vector3i.ZERO ## Coordenada de micro-voxeles de la pieza
	var target_port: String = ""        ## Nombre del puerto ("steer", "throttle", "brake")
	var inverted: bool = false          ## Invierte el sentido de la señal
	var multiplier: float = 1.0         ## Factor de escala o sensibilidad
	var is_toggle: bool = false         ## Si conmuta estado con un pulso en vez de mantener

	func _init(p_source: String = "", p_pos: Vector3i = Vector3i.ZERO, p_port: String = "",
			p_inv: bool = false, p_mult: float = 1.0) -> void:
		source_id = p_source
		target_pos = p_pos
		target_port = p_port
		inverted = p_inv
		multiplier = p_mult

	func to_dict() -> Dictionary:
		return {
			"source": source_id,
			"pos": [target_pos.x, target_pos.y, target_pos.z],
			"port": target_port,
			"inverted": inverted,
			"multiplier": multiplier,
			"is_toggle": is_toggle
		}

	static func from_dict(d: Dictionary) -> InputWire:
		var pos_arr: Array = d.get("pos", [0, 0, 0])
		var pos := Vector3i(int(pos_arr[0]), int(pos_arr[1]), int(pos_arr[2]))
		var wire := InputWire.new(
			str(d.get("source", "")),
			pos,
			str(d.get("port", "")),
			bool(d.get("inverted", false)),
			float(d.get("multiplier", 1.0))
		)
		wire.is_toggle = bool(d.get("is_toggle", false))
		return wire

# ═══════════════════════════════════════════════════════════════════════════════
# 2. FUENTE DE ENTRADA BASE (InputSource)
# ═══════════════════════════════════════════════════════════════════════════════
class InputSource:
	var id: String = ""
	var is_active: bool = false
	var pulse: String = ""               ## Pulso de activación puntual (ej: "W")
	var persistent_stream: String = ""   ## Entrada persistente literal (ej: "WWWWWWW")
	var scalar_value: float = 0.0        ## Valor normalizado (-1.0 a +1.0 o lectura analógica)

	func _init(p_id: String) -> void:
		id = p_id

	func update(_delta: float) -> void:
		pass

# ═══════════════════════════════════════════════════════════════════════════════
# 3. FUENTES ESPECÍFICAS (Jugador y Sensores)
# ═══════════════════════════════════════════════════════════════════════════════

## Fuente del Jugador: teclado/controles con entradas persistentes ("WWWW") vs pulso ("W").
class PlayerKeySource extends InputSource:
	var key_code_positive: Key = KEY_NONE
	var key_code_negative: Key = KEY_NONE
	var token_positive: String = "W"
	var token_negative: String = "S"
	var hold_ticks: int = 0
	var max_stream_length: int = 30
	var toggle_state: bool = false

	func _init(p_id: String, p_key_pos: Key, p_key_neg: Key = KEY_NONE,
			p_tok_pos: String = "W", p_tok_neg: String = "S") -> void:
		super._init(p_id)
		key_code_positive = p_key_pos
		key_code_negative = p_key_neg
		token_positive = p_tok_pos
		token_negative = p_tok_neg

	func update(_delta: float) -> void:
		var pos_pressed: bool = false
		var neg_pressed: bool = false

		if key_code_positive != KEY_NONE:
			pos_pressed = Input.is_physical_key_pressed(key_code_positive) or Input.is_key_pressed(key_code_positive)
		if key_code_negative != KEY_NONE:
			neg_pressed = Input.is_physical_key_pressed(key_code_negative) or Input.is_key_pressed(key_code_negative)

		# Soporte para flechas del teclado y acciones de Godot
		if token_positive == "D":
			pos_pressed = pos_pressed or Input.is_key_pressed(KEY_RIGHT) or Input.is_action_pressed("ui_right")
			neg_pressed = neg_pressed or Input.is_key_pressed(KEY_LEFT) or Input.is_action_pressed("ui_left")
		elif token_positive == "W":
			pos_pressed = pos_pressed or Input.is_key_pressed(KEY_UP) or Input.is_action_pressed("ui_up")
			neg_pressed = neg_pressed or Input.is_key_pressed(KEY_DOWN) or Input.is_action_pressed("ui_down")

		pulse = ""
		if pos_pressed:
			if hold_ticks == 0:
				pulse = token_positive
				toggle_state = not toggle_state
			hold_ticks += 1
			persistent_stream = token_positive.repeat(mini(hold_ticks, max_stream_length))
			scalar_value = 1.0
			is_active = true
		elif neg_pressed:
			if hold_ticks == 0:
				pulse = token_negative
				toggle_state = not toggle_state
			hold_ticks += 1
			persistent_stream = token_negative.repeat(mini(hold_ticks, max_stream_length))
			scalar_value = -1.0
			is_active = true
		else:
			hold_ticks = 0
			persistent_stream = ""
			scalar_value = 0.0
			is_active = false

## Sensor de Velocímetro (Speedometer)
class SpeedometerSensor extends InputSource:
	var current_kmh: float = 0.0

	func _init(p_id: String = "sensor_speed") -> void:
		super._init(p_id)

	func set_speed(kmh: float) -> void:
		current_kmh = kmh
		scalar_value = kmh
		persistent_stream = "SPEED:%.1f" % kmh
		is_active = absf(kmh) > 0.5

## Sensor de Altímetro (Altimeter)
class AltimeterSensor extends InputSource:
	var current_altitude: float = 0.0

	func _init(p_id: String = "sensor_alt") -> void:
		super._init(p_id)

	func set_altitude(alt: float) -> void:
		current_altitude = alt
		scalar_value = alt
		persistent_stream = "ALT:%.1f" % alt
		is_active = true

# ═══════════════════════════════════════════════════════════════════════════════
# 4. BUS DE ENTRADAS (InputBus)
# ═══════════════════════════════════════════════════════════════════════════════
class InputBus:
	var wires: Array[InputWire] = []
	var sources: Dictionary = {} ## ID String -> InputSource
	var is_customized: bool = false ## True si el cableado fue editado o configurado explícitamente

	func _init() -> void:
		_setup_default_sources()

	func _setup_default_sources() -> void:
		register_source(PlayerKeySource.new("throttle", KEY_W, KEY_S, "W", "S"))
		register_source(PlayerKeySource.new("steer", KEY_D, KEY_A, "D", "A"))
		register_source(PlayerKeySource.new("brake", KEY_SPACE, KEY_NONE, "SPACE", ""))
		register_source(SpeedometerSensor.new("sensor_speed"))
		register_source(AltimeterSensor.new("sensor_alt"))

	func register_source(src: InputSource) -> void:
		sources[src.id] = src

	func add_wire(wire: InputWire) -> void:
		is_customized = true
		remove_wire(wire.target_pos, wire.target_port)
		wires.append(wire)

	func clear_wires() -> void:
		wires.clear()
		is_customized = true

	func remove_wire(pos: Vector3i, port: String) -> void:
		for i in range(wires.size() - 1, -1, -1):
			if wires[i].target_pos == pos and wires[i].target_port == port:
				wires.remove_at(i)

	func remove_wires_for_target(pos: Vector3i) -> void:
		for i in range(wires.size() - 1, -1, -1):
			if wires[i].target_pos == pos:
				wires.remove_at(i)

	func has_wire_for_port(pos: Vector3i, port: String) -> bool:
		for w in wires:
			if w.target_pos == pos and w.target_port == port:
				return true
		return false

	func get_wire_for_port(pos: Vector3i, port: String) -> InputWire:
		for w in wires:
			if w.target_pos == pos and w.target_port == port:
				return w
		return null

	func get_port_scalar(pos: Vector3i, port: String) -> float:
		var wire := get_wire_for_port(pos, port)
		if wire == null:
			return 0.0
		var src: InputSource = sources.get(wire.source_id, null)
		if src == null:
			return 0.0
		var val: float = src.scalar_value
		if wire.inverted:
			val = -val
		return val * wire.multiplier

	func get_port_stream(pos: Vector3i, port: String) -> String:
		var wire := get_wire_for_port(pos, port)
		if wire == null:
			return ""
		var src: InputSource = sources.get(wire.source_id, null)
		if src == null:
			return ""
		return src.persistent_stream

	func update(delta: float) -> void:
		for src_id in sources:
			var src: InputSource = sources[src_id]
			src.update(delta)

	## Generador automático de cables para retrocompatibilidad con vehículos que no tienen asignaciones explícitas.
	## Asigna 'steer' a las ruedas delanteras, 'throttle' a los motores y 'brake' a las ruedas.
	func generate_default_wires(parts: Array) -> void:
		wires.clear()
		var wheels: Array[PartConfig] = []
		var motors: Array[PartConfig] = []

		for raw in parts:
			var p := raw as PartConfig
			if p == null:
				continue
			if PartData.is_wheel(p.part_type):
				wheels.append(p)
			elif PartData.is_motor(p.part_type):
				motors.append(p)

		if wheels.is_empty():
			return

		var min_z: float = INF
		var max_z: float = -INF
		for w in wheels:
			var z := float(w.position.z)
			if z < min_z: min_z = z
			if z > max_z: max_z = z

		var mid_z := (min_z + max_z) * 0.5
		for w in wheels:
			var is_front: bool = (float(w.position.z) <= mid_z) or (absf(max_z - min_z) < 1.0)
			if is_front:
				add_wire(InputWire.new("steer", w.position, "steer", false, 1.0))
			add_wire(InputWire.new("brake", w.position, "brake", false, 1.0))

		for m in motors:
			add_wire(InputWire.new("throttle", m.position, "throttle", false, 1.0))

		is_customized = false # Asignación automática por defecto (no personalizada por el usuario)

	func serialize_wires() -> Array[Dictionary]:
		var result: Array[Dictionary] = []
		for w in wires:
			result.append(w.to_dict())
		return result

	func deserialize_wires(data: Array) -> void:
		wires.clear()
		is_customized = true
		for d in data:
			if d is Dictionary:
				wires.append(InputWire.from_dict(d as Dictionary))
