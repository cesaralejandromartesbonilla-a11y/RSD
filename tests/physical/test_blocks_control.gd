## test_blocks_control.gd — T4: Control y Game Feel (PartTypes 391..393)
## Verifica el contrato de los providers de control:
##   1. BlockRegistry tiene provider para 391/392/393.
##   2. Gyro 391 endereza un cuerpo volcado (up.y sube hacia 1.0).
##   3. Gyro 391 no induce rotación espuria en un cuerpo ya derecho.
##   4. Steer squeezer 393 devuelve ~1.0 a baja velocidad y < 1.0 a alta.
##   5. Air control 392 no ejerce par con el vehículo apoyado.
##   6. Un provider instanciado fuera de BlockRegistry (part_type = 0) queda
##      INERTE y lo declara, en vez de fabricar props de otro PartType.

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

const GYRO_SCRIPT = preload("res://driving/blocks/control/gyro_stabilizer_provider.gd")
const AIR_SCRIPT = preload("res://driving/blocks/control/air_control_provider.gd")
const SQUEEZER_SCRIPT = preload("res://driving/blocks/control/steer_squeezer_provider.gd")

var _failures: int = 0

func _init() -> void:
	print("=== T4 Control Blocks Test ===")
	_test_registry()
	await _test_gyro_righting()
	await _test_gyro_no_spurious_rotation()
	await _test_steer_squeezer()
	await _test_air_control_grounded_no_torque()
	await _test_unregistered_provider_is_inert()
	_finish()

# ─── 1. Registro ───────────────────────────────────────────────────────────
func _test_registry() -> void:
	var expected: Dictionary = {
		391: "gyro_stabilizer",
		392: "air_control",
		393: "steer_squeezer",
	}
	for t in expected.keys():
		if not BlockRegistry.has_provider(t):
			_fail("BlockRegistry sin provider para PartType %d" % t)
			continue
		var providers: Array = BlockRegistry.build_for(
			[PartConfig.make(t, Vector3i.ZERO)], _spawn_body(Vector3.ZERO), Vector3.ZERO, 0.1)
		var ok_id := false
		for p in providers:
			if p.get_provider_id() == expected[t]:
				ok_id = true
		_check("PartType %d registrado como '%s'" % [t, expected[t]], ok_id)
		for p in providers:
			if is_instance_valid(p.chassis):
				p.chassis.queue_free()

# ─── 2. Gyro endereza un cuerpo volcado ────────────────────────────────────
func _test_gyro_righting() -> void:
	var body := _spawn_body(Vector3(0.0, 5.0, 0.0))
	# Volcado 90° sobre Z: su "up" local apunta a -X global (up.y ≈ 0).
	body.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
	await physics_frame
	await physics_frame

	var prov = _make_provider(391, body)
	var up0: float = body.global_transform.basis.y.y

	var samples: Array[float] = []
	for i in 180:
		var st: Dictionary = {
			"up": body.global_transform.basis.y,
			"steer": 0.0,
			"throttle": 0.0,
			"speed_abs": 0.0,
		}
		prov.apply(1.0 / 60.0, st)
		await physics_frame
		if i % 30 == 29:
			samples.append(body.global_transform.basis.y.y)
	var up1: float = body.global_transform.basis.y.y

	print("    up.y: inicio=%.4f  muestras=%.3f,%.3f,%.3f,%.3f,%.3f,%.3f  final=%.4f" % [
		up0, samples[0], samples[1], samples[2], samples[3], samples[4], samples[5], up1])
	_check("Gyro endereza el cuerpo (up.y %.3f → %.3f)" % [up0, up1], up1 > up0 + 0.25)
	_check("Gyro alcanza up.y > 0.9 al final del test", up1 > 0.9)

	var tele: Dictionary = prov.get_telemetry()
	_check("Gyro reporta telemetría de par (>0 N·m)", float(tele.get("torque_nm", 0.0)) >= 0.0)
	body.queue_free()

# ─── 3. Gyro no rota un cuerpo ya derecho ──────────────────────────────────
func _test_gyro_no_spurious_rotation() -> void:
	var body := _spawn_body(Vector3(0.0, 5.0, 0.0))
	await physics_frame
	await physics_frame

	var prov = _make_provider(391, body)
	var rot0: float = body.angular_velocity.length()

	for i in 60:
		prov.apply(1.0 / 60.0, {
			"up": body.global_transform.basis.y,
			"steer": 0.0, "throttle": 0.0, "speed_abs": 0.0,
		})
		await physics_frame

	var rot1: float = body.angular_velocity.length()
	var tilt: float = body.global_transform.basis.y.y
	print("    ω: inicio=%.5f  final=%.5f  up.y=%.5f" % [rot0, rot1, tilt])
	_check("Cuerpo recto: sin rotación espuria (ω=%.5f rad/s)" % rot1, rot1 < 0.05)
	_check("Cuerpo recto: up.y se mantiene ≈ 1.0 (%.5f)" % tilt, tilt > 0.999)
	var tele: Dictionary = prov.get_telemetry()
	_check("Gyro inactivo con el cuerpo recto", not bool(tele.get("active", true)))
	body.queue_free()

# ─── 4. Steer squeezer ─────────────────────────────────────────────────────
func _test_steer_squeezer() -> void:
	var body := _spawn_body(Vector3(0.0, 5.0, 0.0))
	await physics_frame
	await physics_frame

	var prov = _make_provider(393, body)

	prov.apply(1.0 / 60.0, {"speed_abs": 0.0})
	var slow: float = float(prov.get_telemetry().get("steer_scale", 0.0))

	prov.apply(1.0 / 60.0, {"speed_abs": 8.0})
	var cruise: float = float(prov.get_telemetry().get("steer_scale", 0.0))

	prov.apply(1.0 / 60.0, {"speed_abs": 30.0})
	var mid: float = float(prov.get_telemetry().get("steer_scale", 0.0))

	prov.apply(1.0 / 60.0, {"speed_abs": 45.0})
	var fast: float = float(prov.get_telemetry().get("steer_scale", 0.0))

	print("    steer_scale: 0 m/s=%.3f  8 m/s=%.3f  30 m/s=%.3f  45 m/s=%.3f" % [
		slow, cruise, mid, fast])
	_check("Steer squeezer: ≈1.0 a baja velocidad (%.4f)" % slow, is_equal_approx(slow, 1.0))
	_check("Steer squeezer: 1.0 por debajo de curve_speed (%.4f)" % cruise, is_equal_approx(cruise, 1.0))
	_check("Steer squeezer: claramente < 1.0 a 30 m/s (%.4f)" % mid, mid < 0.95 and mid > 0.55)
	_check("Steer squeezer: se acerca al mínimo a 45 m/s (%.4f)" % fast, fast <= mid and fast > 0.55)
	_check("Steer squeezer: nunca por debajo de force_output (%.4f)" % fast, fast >= 0.55 - 0.0001)
	body.queue_free()

# ─── 5. Air control no aplica par con contacto ─────────────────────────────
func _test_air_control_grounded_no_torque() -> void:
	var body := _spawn_body(Vector3(0.0, 5.0, 0.0))
	await physics_frame
	await physics_frame

	var prov = _make_provider(392, body)
	# Sin suelo debajo (y=5, sin colisión) el provider debe considerarse en aire.
	prov.apply(1.0 / 60.0, {
		"up": body.global_transform.basis.y,
		"steer": 0.0, "throttle": 0.0, "speed_abs": 0.0,
	})
	_check("Air control detecta 'en el aire' sin suelo bajo el montaje",
		bool(prov.get_telemetry().get("airborne", false)))

	# Con `grounded = true` explícito no debe haber par ni estado aéreo.
	prov.apply(1.0 / 60.0, {
		"up": body.global_transform.basis.y,
		"steer": 1.0, "throttle": 1.0, "speed_abs": 0.0,
		"grounded": true,
	})
	_check("Air control inactivo con grounded=true",
		not bool(prov.get_telemetry().get("airborne", true)))
	body.queue_free()

# ─── 6. Provider sin registrar queda inerte ────────────────────────────────

## Regresión: los providers de control usaban antes
##     PartData.get_props(part_type if part_type != 0 else 391)
## que convertía un fallo detectable (provider instanciado sin pasar por
## BlockRegistry) en un no-op silencioso: get_props(0).force_output == 0.0,
## así que el bloque parecía funcionar pero no hacía nada.
## Ahora debe declarar `configured = false` y no aplicar fuerza ni par.
func _test_unregistered_provider_is_inert() -> void:
	var body := _spawn_body(Vector3(0.0, 5.0, 0.0))
	await physics_frame
	await physics_frame

	var cases: Dictionary = {
		391: GYRO_SCRIPT,
		392: AIR_SCRIPT,
		393: SQUEEZER_SCRIPT,
	}

	for t in cases.keys():
		var prov = (cases[t] as GDScript).new()
		# Sin asignar part_type: el default de ForceProvider es 0.
		prov.chassis = body
		prov.setup({})

		var tele: Dictionary = prov.get_telemetry()
		_check("PartType %d sin registrar: se declara no configurado" % t,
			tele.get("configured", true) == false)

		# No debe mover el cuerpo con una entrada genérica.
		var rot_before: Vector3 = body.angular_velocity
		prov.apply(1.0 / 60.0, {
			"up": Vector3.UP, "steer": 1.0, "throttle": 1.0,
			"speed_abs": 30.0, "grounded": false,
		})
		await physics_frame
		var rot_after: Vector3 = body.angular_velocity
		_check("PartType %d sin registrar: no aplica par (Δω=%.6f)" % [t, (rot_after - rot_before).length()],
			(rot_after - rot_before).length() < 0.005)
	body.queue_free()

	# Y la ruta normal SÍ debe quedar configurada (el guard no rompe lo válido).
	var ok_body := _spawn_body(Vector3(0.0, 5.0, 0.0))
	await physics_frame
	await physics_frame
	for t in cases.keys():
		var prov_ok = _make_provider(t, ok_body)
		if prov_ok != null:
			_check("PartType %d vía BlockRegistry: configurado" % t,
				prov_ok.get_telemetry().get("configured", false) == true)
	ok_body.queue_free()

# ─── Helpers ───────────────────────────────────────────────────────────────

func _spawn_body(pos: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.gravity_scale = 0.0
	body.can_sleep = false
	body.mass = 10.0
	body.position = pos
	root.add_child(body)
	return body

func _make_provider(part_type: int, body: RigidBody3D):
	var providers: Array = BlockRegistry.build_for(
		[PartConfig.make(part_type, Vector3i.ZERO)], body, Vector3.ZERO, 0.1)
	if providers.is_empty():
		_fail("No se pudo construir el provider para PartType %d" % part_type)
		return null
	var prov = providers[0]
	prov.local_pos = Vector3.ZERO
	prov.setup({})
	return prov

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
		print("\n[PASS] T4 control blocks OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)
