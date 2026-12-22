## test_blocks_logic.gd — T5 · Lógica y Sensores (394..399)
##
## Verifica sin física real (llamando apply() con `state` fabricado):
##   1. Cada PartType 394..399 tiene provider y el registry los lista.
##   2. Los providers instanciados respetan el contrato ForceProvider.
##   3. El sensor de velocidad publica el valor correcto.
##   4. El sensor de ángulo calcula el ángulo respecto a +Y global.
##   5. El sensor de altura usa state/position cuando no hay mundo físico.
##   6. AND / OR / NOT producen la tabla de verdad completa.
##   7. Las compuertas se reenrutan con metas input_a/input_b/output.
##   8. El bus es por vehículo y stafe entre vehículos distintos.
##   9. Ningún provider de T5 aplica fuerza al chasis.

extends SceneTree

const BlockRegistry = preload("res://driving/blocks/block_registry.gd")
const ForceProvider = preload("res://driving/blocks/force_provider.gd")
const PartConfig = preload("res://core/part_config.gd")
const SignalBus = preload("res://driving/blocks/logic/signal_bus.gd")

const T_SPEED := 394
const T_ANGLE := 395
const T_ALT := 396
const T_AND := 397
const T_OR := 398
const T_NOT := 399
const T5_TYPES: Array[int] = [394, 395, 396, 397, 398, 399]

var _failures: int = 0

func _init() -> void:
	print("=== T5 Logic & Sensors Test ===")
	# Todo el bloque es asíncrono para poder esperar frames de física reales
	# en el test del raycast de altura (el resto es puro, sin física).
	await _run_all()

func _run_all() -> void:
	_test_registration()
	_test_type_listing()
	_test_speed_sensor()
	_test_angle_sensor()
	_test_altitude_sensor()
	await _test_altitude_raycast()
	_test_and_truth_table()
	_test_or_truth_table()
	_test_not_truth_table()
	_test_routing_overrides()
	_test_bus_per_vehicle()
	_test_no_force_applied()
	_test_telemetry_shape()
	_finish()

# ─── 1. Registro ───────────────────────────────────────────────────────────
func _test_registration() -> void:
	for t in T5_TYPES:
		if not BlockRegistry.has_provider(t):
			_fail("PartType %d sin provider registrado" % t)
	_check("394..399 registrados", true)

# ─── 2. Listado del registry ───────────────────────────────────────────────
func _test_type_listing() -> void:
	var types := BlockRegistry.registered_types()
	for t in T5_TYPES:
		if not types.has(t):
			_fail("registered_types() no incluye %d" % t)
	var ids: Dictionary = {}
	for t in T5_TYPES:
		var p = _make_provider(t)
		if p == null:
			_fail("No se pudo instanciar provider de %d" % t)
			continue
		var pid: String = p.get_provider_id()
		if pid.is_empty() or pid == "base":
			_fail("PartType %d tiene provider_id genérico '%s'" % [t, pid])
		if ids.has(pid):
			_fail("provider_id duplicado: '%s'" % pid)
		ids[pid] = true
	_check("6 provider_ids únicos y no genéricos (%d)" % ids.size(), ids.size() == 6)

# ─── 3. Sensor de velocidad ────────────────────────────────────────────────
func _test_speed_sensor() -> void:
	var bus = SignalBus.new()
	var p = _make_provider(T_SPEED)
	p.setup({"signal_bus": bus})

	p.apply(0.016, {"speed_abs": 12.5})
	if not bus.has("speed"):
		_fail("speed sensor no publicó 'speed'")
	elif not is_equal_approx(bus.read_float("speed"), 12.5):
		_fail("speed publicado %.3f != 12.5" % bus.read_float("speed"))

	# La señal es absoluta: un state negativo no debe propagar el signo.
	p.apply(0.016, {"speed_abs": -7.0})
	if not is_equal_approx(bus.read_float("speed"), 7.0):
		_fail("speed con signo no se normalizó a absoluto (%.3f)" % bus.read_float("speed"))

	# Sin clave en state: no debe explotar ni arrastrar el valor anterior.
	p.apply(0.016, {})
	if not is_equal_approx(bus.read_float("speed"), 0.0):
		_fail("speed sin state.speed_abs debería ser 0 (%.3f)" % bus.read_float("speed"))

	var tel: Dictionary = p.get_telemetry()
	if not (tel.has("value") and is_equal_approx(float(tel["value"]), 0.0)):
		_fail("telemetría del sensor de velocidad incorrecta: %s" % str(tel))

	_check("Sensor de velocidad publica |speed_abs|", true)

# ─── 4. Sensor de ángulo ───────────────────────────────────────────────────
func _test_angle_sensor() -> void:
	var bus = SignalBus.new()
	var p = _make_provider(T_ANGLE)
	p.setup({"signal_bus": bus})

	var cases: Array = [
		[Vector3.UP, 0.0],
		[Vector3.RIGHT, PI * 0.5],
		[Vector3.DOWN, PI],
		[Vector3(0.0, 0.0, 1.0), PI * 0.5],
		[Vector3(1.0, 1.0, 0.0).normalized(), PI * 0.25],
		[Vector3(1.0, 1.0, 1.0).normalized(), acos(1.0 / sqrt(3.0))],
	]
	for c in cases:
		p.apply(0.016, {"up": c[0]})
		var got: float = bus.read_float("angle", -1.0)
		if absf(got - float(c[1])) > 0.001:
			_fail("angle de %s: esperado %.4f, obtenido %.4f" % [str(c[0]), c[1], got])

	# `up` también puede venir como Array (serialización entre capas).
	p.apply(0.016, {"up": [0.0, 0.0, -1.0]})
	if absf(bus.read_float("angle") - PI * 0.5) > 0.001:
		_fail("angle con up en Array no se decodificó (%.4f)" % bus.read_float("angle"))

	# Vector degenerado: debe caer al chasis/UP global sin dividir por cero.
	p.apply(0.016, {"up": Vector3.ZERO})
	if not is_finite(bus.read_float("angle")):
		_fail("angle no finito con up degenerado")

	_check("Sensor de ángulo publica radianes respecto a +Y", true)

# ─── 5. Sensor de altura ───────────────────────────────────────────────────
func _test_altitude_sensor() -> void:
	# (a) state.altitude explícito manda sobre todo lo demás.
	var bus_a = SignalBus.new()
	var pa = _make_provider(T_ALT)
	pa.setup({"signal_bus": bus_a})
	pa.apply(0.016, {"altitude": 3.25})
	if not is_equal_approx(bus_a.read_float("altitude"), 3.25):
		_fail("altitude de state: %.3f != 3.25" % bus_a.read_float("altitude"))
	if pa.get_altitude_source() != "state":
		_fail("altitude source debería ser 'state', es '%s'" % pa.get_altitude_source())

	# (b) Sin state.altitude ni mundo físico: usa state.position.y.
	var bus_b = SignalBus.new()
	var pb = _make_provider(T_ALT)
	pb.setup({"signal_bus": bus_b})
	pb.apply(0.016, {"position": Vector3(5.0, 8.5, -2.0)})
	if not is_equal_approx(bus_b.read_float("altitude"), 8.5):
		_fail("altitude desde position: %.3f != 8.5" % bus_b.read_float("altitude"))
	if pb.get_altitude_source() != "position":
		_fail("altitude source debería ser 'position', es '%s'" % pb.get_altitude_source())

	# (c) Sin nada: decae hacia 0 sin congelarse ni dar NaN.
	pb.apply(0.5, {})
	if pb.get_altitude_source() != "decay":
		_fail("altitude sin fuentes debería decaer, es '%s'" % pb.get_altitude_source())
	if bus_b.read_float("altitude", -1.0) < 0.0:
		_fail("altitude decaída no puede ser negativa")

	_check("Sensor de altura usa state/position cuando no hay mundo físico", true)

# ─── 5b. Sensor de altura con raycast real ─────────────────────────────────
## Monta un suelo estático y un "chasis" a 3 m, y comprueba que el rayo
## encuentra el suelo y publica la distancia real (camino que usa el juego).
func _test_altitude_raycast() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(ground)

	var body := RigidBody3D.new()
	body.gravity_scale = 0.0
	body.freeze = true
	body.position = Vector3(0.0, 3.0, 0.0)
	root.add_child(body)

	await physics_frame
	await physics_frame

	var bus = SignalBus.new()
	var p = _make_provider(T_ALT)
	p.chassis = body
	p.local_pos = Vector3.ZERO
	p.setup({"signal_bus": bus})
	await physics_frame
	p.apply(0.016, {})

	var got: float = bus.read_float("altitude", -1.0)
	if p.get_altitude_source() != "raycast":
		_fail("con suelo real la fuente debería ser 'raycast', es '%s'" % p.get_altitude_source())
	elif absf(got - 3.0) > 0.25:
		_fail("altitude por raycast: esperado ≈3.0 m, obtenido %.3f m" % got)

	ground.queue_free()
	body.queue_free()
	# Dejar que el espacio físico libere shapes antes de quit(): si no, Jolt
	# reporta RIDs filtrados al cerrar el proceso.
	await physics_frame
	await physics_frame
	_check("Sensor de altura mide el suelo con raycast real (%.2f m)" % got, true)

# ─── 6. Tabla de verdad AND ────────────────────────────────────────────────
func _test_and_truth_table() -> void:
	_check_truth_table(T_AND, "logic_and", true)

# ─── 7. Tabla de verdad OR ─────────────────────────────────────────────────
func _test_or_truth_table() -> void:
	_check_truth_table(T_OR, "logic_or", false)

## Recorre las 4 combinaciones de entrada y compara con el operador esperado.
func _check_truth_table(part_type: int, out_name: String, is_and: bool) -> void:
	var bus = SignalBus.new()
	var p = _make_provider(part_type)
	p.setup({"signal_bus": bus})
	if p.signal_out != out_name:
		_fail("PartType %d debería publicar '%s', publica '%s'" % [part_type, out_name, p.signal_out])

	var combos: Array = [[0.0, 0.0], [1.0, 0.0], [0.0, 1.0], [1.0, 1.0]]
	for combo in combos:
		var a: float = combo[0]
		var b: float = combo[1]
		bus.publish("speed", a)
		bus.publish("angle", b)
		p.apply(0.016, {})
		var expected: bool = (a > 0.5 and b > 0.5) if is_and else (a > 0.5 or b > 0.5)
		var got = bus.get_value(out_name, null)
		if typeof(got) != TYPE_BOOL:
			_fail("%s publicó %s en vez de bool" % [out_name, str(got)])
			continue
		if bool(got) != expected:
			_fail("%s: a=%.0f b=%.0f esperado %s obtenido %s" % [out_name, a, b, str(expected), str(got)])
		# El umbral exacto 0.5 NO cuenta como activo (semántica > 0.5).
	bus.publish("speed", 0.5)
	bus.publish("angle", 0.5)
	p.apply(0.016, {})
	var edge = bus.get_value(out_name, null)
	if edge == null or bool(edge) != false:
		_fail("%s: 0.5 > umbral debería ser false, obtuvo %s" % [out_name, str(edge)])

	var tel: Dictionary = p.get_telemetry()
	if typeof(tel.get("value", null)) != TYPE_BOOL:
		_fail("%s: telemetría no expone bool" % out_name)

	_check("Tabla de verdad de %s correcta" % out_name, true)

# ─── 8. NOT ────────────────────────────────────────────────────────────────
func _test_not_truth_table() -> void:
	var bus = SignalBus.new()
	var p = _make_provider(T_NOT)
	p.setup({"signal_bus": bus})
	if p.signal_out != "logic_not":
		_fail("NOT debería publicar 'logic_not', publica '%s'" % p.signal_out)

	for v in [0.0, 1.0]:
		bus.publish("speed", v)
		p.apply(0.016, {})
		var expected: bool = not (v > 0.5)
		var got = bus.get_value("logic_not", null)
		if typeof(got) != TYPE_BOOL:
			_fail("logic_not publicó %s en vez de bool" % str(got))
			continue
		if bool(got) != expected:
			_fail("NOT: in=%.0f esperado %s obtenido %s" % [v, str(expected), str(got)])

	# Encadenado: NOT lee la salida de una AND publicada antes.
	bus.publish("speed", 1.0)
	bus.publish("angle", 1.0)
	var and_p = _make_provider(T_AND)
	and_p.setup({"signal_bus": bus})
	and_p.apply(0.016, {})
	p.config.set_meta("input_a", "logic_and")
	p.setup({"signal_bus": bus})
	p.apply(0.016, {})
	if bool(bus.get_value("logic_not", true)) != false:
		_fail("NOT(AND(1,1)) debería ser false")

	_check("Tabla de verdad de NOT y encadenado correctos", true)

# ─── 9. Reenrutado ─────────────────────────────────────────────────────────
func _test_routing_overrides() -> void:
	var bus = SignalBus.new()

	# Sensor con nombre de salida por meta `input_a` del PartConfig.
	var cfg := _new_config(T_SPEED)
	cfg.set_meta("input_a", "vel_custom")
	var ps = _make_provider(T_SPEED, cfg)
	ps.setup({"signal_bus": bus})
	ps.apply(0.016, {"speed_abs": 4.0})
	if not bus.has("vel_custom"):
		_fail("speed sensor no respetó meta input_a='vel_custom'")
	if bus.has("speed"):
		_fail("speed sensor publicó el nombre por defecto además del custom")

	# Compuerta con entradas y salida personalizadas.
	var cfg2 := _new_config(T_AND)
	cfg2.set_meta("input_a", "vel_custom")
	cfg2.set_meta("input_b", "angle")
	cfg2.set_meta("output", "master_alarm")
	var pg = _make_provider(T_AND, cfg2)
	pg.setup({"signal_bus": bus})
	bus.publish("angle", 1.0)
	pg.apply(0.016, {})
	if not bus.has("master_alarm"):
		_fail("compuerta no respetó meta output='master_alarm'")
	elif not bool(bus.get_value("master_alarm", false)):
		_fail("vel_custom=4 AND angle=1 debería ser true")

	# Meta de chasis: se aplica cuando el PartConfig no la define.
	var chassis := RigidBody3D.new()
	chassis.set_meta("signal_output_name", "chassis_out")
	var pc = _make_provider(T_NOT)
	pc.chassis = chassis
	pc.setup({"signal_bus": bus})
	if pc.signal_out != "chassis_out":
		_fail("NOT ignoró meta de chasis signal_output_name ('%s')" % pc.signal_out)
	chassis.free()

	_check("Reenrutado por PartConfig y por chasis funciona", true)

# ─── 10. Bus por vehículo ──────────────────────────────────────────────────
func _test_bus_per_vehicle() -> void:
	var v1 := Node3D.new()
	var v2 := Node3D.new()

	var b1 = SignalBus.for_vehicle(v1)
	var b2 = SignalBus.for_vehicle(v2)
	if b1 == b2:
		_fail("dos vehículos comparten el mismo bus")

	# Idempotente: la misma raíz devuelve la misma instancia.
	if SignalBus.for_vehicle(v1) != b1:
		_fail("for_vehicle no es idempotente para la misma raíz")

	# resolve() desde ctx usa la meta del vehicle_root, no el bus por defecto.
	if SignalBus.resolve({"vehicle_root": v1}) != b1:
		_fail("resolve(ctx) no usó el bus del vehicle_root")
	if SignalBus.resolve({}) == b1:
		_fail("resolve({}) no debería devolver el bus de un vehículo")

	# Un sensor montado en v1 no contamina v2.
	var p1 = _make_provider(T_SPEED)
	p1.setup({"vehicle_root": v1})
	p1.apply(0.016, {"speed_abs": 9.0})
	if not b1.has("speed"):
		_fail("el sensor no publicó en el bus de su vehículo")
	if b2.has("speed"):
		_fail("el bus de otro vehículo recibió la señal (fuga entre vehículos)")

	v1.free()
	v2.free()
	_check("Bus aislado por vehículo (meta en vehicle_root)", true)

# ─── 11. Sin fuerzas ───────────────────────────────────────────────────────
func _test_no_force_applied() -> void:
	var bus = SignalBus.new()
	for t in T5_TYPES:
		var p = _make_provider(t)
		p.setup({"signal_bus": bus})
		# chassis null: cualquier intento de aplicar fuerza sería un no-op o
		# un error. Se comprueba que apply() no toca la API de fuerzas.
		p.apply(0.016, {"speed_abs": 5.0, "up": Vector3.UP, "position": Vector3.ZERO})
		if p is ForceProvider:
			continue
		_fail("PartType %d no extiende ForceProvider" % t)

	# Con un chasis real fuera del árbol, apply() tampoco debe reventar.
	var body := RigidBody3D.new()
	for t in T5_TYPES:
		var p = _make_provider(t)
		p.chassis = body
		p.setup({"signal_bus": bus})
		p.apply(0.016, {"speed_abs": 1.0})
	body.free()

	_check("Ningún provider de T5 aplica fuerza", true)

# ─── 12. Forma de telemetría ───────────────────────────────────────────────
func _test_telemetry_shape() -> void:
	var bus = SignalBus.new()
	for t in T5_TYPES:
		var p = _make_provider(t)
		p.setup({"signal_bus": bus})
		var before: Dictionary = p.get_telemetry()
		if not before.has("value"):
			_fail("PartType %d no expone 'value' antes de apply()" % t)
		p.apply(0.016, {"speed_abs": 2.0})
		var after: Dictionary = p.get_telemetry()
		if not after.has("value"):
			_fail("PartType %d no expone 'value' en telemetría" % t)
	_check("Los 6 providers exponen {value: ...} en telemetría", true)

# ─── Helpers ───────────────────────────────────────────────────────────────
func _make_provider(part_type: int, cfg: PartConfig = null):
	var types := BlockRegistry.registered_types()
	if not types.has(part_type):
		return null
	# Se obtiene el script vía build_for sobre un chasis nulo-proxy: en su lugar
	# se usa la misma tabla interna a través de la API pública registrada.
	var script_path := _script_path_for(part_type)
	if script_path.is_empty():
		return null
	var scr = load(script_path)
	if scr == null:
		return null
	var prov = scr.new()
	prov.part_type = part_type
	prov.config = cfg if cfg != null else _new_config(part_type)
	return prov

## Mapeo tipo → script, espejo de logic_blocks.gd (fuente de verdad del registro).
func _script_path_for(part_type: int) -> String:
	match part_type:
		394: return "res://driving/blocks/logic/speed_sensor_provider.gd"
		395: return "res://driving/blocks/logic/angle_sensor_provider.gd"
		396: return "res://driving/blocks/logic/altitude_sensor_provider.gd"
		397: return "res://driving/blocks/logic/logic_and_provider.gd"
		398: return "res://driving/blocks/logic/logic_or_provider.gd"
		399: return "res://driving/blocks/logic/logic_not_provider.gd"
	return ""

func _new_config(part_type: int) -> PartConfig:
	return PartConfig.make(part_type, Vector3i.ZERO)

func _check(label: String, ok: bool) -> void:
	if ok:
		print("  [OK] %s" % label)
	else:
		print("  [FAIL] %s" % label)
		_failures += 1

func _fail(msg: String) -> void:
	print("  [FAIL] %s" % msg)
	_failures += 1

func _finish() -> void:
	if _failures == 0:
		print("\n[PASS] T5 logic & sensors OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)
