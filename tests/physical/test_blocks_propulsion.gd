## test_blocks_propulsion.gd
## Verifica el track T1 (Propulsión, PartTypes 380..384).
##
##   1. Registro: BlockRegistry tiene provider y get_provider_id() único.
##   2. Jet 380: acelera en su eje de empuje con throttle=1; no con throttle=0.
##   3. Dos jets 380 apuntando hacia abajo: el cuerpo sube.
##   4. Cohete 382: menos empuje a alta velocidad inicial que a baja.
##   5. Thruster 384: empuja sin throttle.
##
## Todas las medidas son Δv reales sobre un RigidBody3D en Jolt. Nada de PASS
## hardcodeado.
##
## Ejecutar:
##   <godot> --headless --script tests/physical/test_blocks_propulsion.gd

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const PartData = preload("res://core/part_data.gd")
const BlockRegistry = preload("res://driving/blocks/block_registry.gd")
const ForceProvider = preload("res://driving/blocks/force_provider.gd")

## Masa de prueba: da aceleraciones legibles sin Δv absurdos.
const MASS: float = 200.0

var _failures: int = 0

func _init() -> void:
	print("=== T1 Propulsion Test (380..384) ===")
	_test_registry()
	await _test_jet_throttle_on()
	await _test_jet_throttle_off()
	await _test_two_jets_down_rises()
	await _test_rocket_speed_falloff()
	await _test_thruster_without_throttle()
	_finish()

# ─── 1. Registro ───────────────────────────────────────────────────────────
func _test_registry() -> void:
	var types: Array[int] = [380, 381, 382, 383, 384]
	var ids: Dictionary = {}
	for t in types:
		if not BlockRegistry.has_provider(t):
			_fail("BlockRegistry sin provider para PartType %d" % t)
			continue
		var prov = _new_provider(t)
		if prov == null:
			_fail("No se pudo instanciar provider de PartType %d" % t)
			continue
		var pid: String = prov.get_provider_id()
		if pid.is_empty() or pid == "base":
			_fail("PartType %d no sobreescribe get_provider_id()" % t)
		if ids.has(pid):
			_fail("get_provider_id() duplicado '%s' (%d y %d)" % [pid, ids[pid], t])
		ids[pid] = t
		if not (prov is ForceProvider):
			_fail("Provider de PartType %d no extiende ForceProvider" % t)
	_check("380..384 registrados con provider_id único (%d)" % ids.size(), ids.size() == 5)

# ─── 2. Jet 380 con acelerador ─────────────────────────────────────────────
func _test_jet_throttle_on() -> void:
	var body := _make_body()
	var prov: ForceProvider = _new_provider(380)
	prov.chassis = body
	prov.local_pos = Vector3.ZERO
	prov.local_basis = Basis.IDENTITY
	await _settle(body)
	var axis: Vector3 = prov.thrust_direction()

	var before: Vector3 = body.linear_velocity
	for i in 30:
		prov.apply(1.0 / 60.0, _state(body, 1.0))
		await physics_frame
	var dv: Vector3 = body.linear_velocity - before

	# La fuerza va sobre -Z local, que con bases identidad es -Z mundo.
	_check("Jet 380 con throttle=1 acelera en -Z (Δv=%.3f m/s)" % dv.z, dv.z < -0.5)
	_check("Jet 380 no acelera en Y con bases alineadas (Δv.y=%.3f)" % dv.y, absf(dv.y) < 0.5)
	_check("thrust_direction() es -Z con bases identidad (%.2f, %.2f, %.2f)" % [axis.x, axis.y, axis.z],
		axis.is_equal_approx(Vector3(0, 0, -1)))
	body.queue_free()

# ─── 2b. Jet 380 sin acelerador ────────────────────────────────────────────
func _test_jet_throttle_off() -> void:
	var body := _make_body()
	var prov: ForceProvider = _new_provider(380)
	prov.chassis = body
	prov.local_pos = Vector3.ZERO
	prov.local_basis = Basis.IDENTITY
	await _settle(body)

	var before: Vector3 = body.linear_velocity
	for i in 30:
		prov.apply(1.0 / 60.0, _state(body, 0.0))
		await physics_frame
	var dv: float = (body.linear_velocity - before).length()

	_check("Jet 380 con throttle=0 NO acelera (|Δv|=%.4f m/s)" % dv, dv < 0.05)
	_check("Jet 380 telemetría inactiva sin throttle", not bool(prov.get_telemetry().get("active", true)))
	body.queue_free()

# ─── 3. Dos jets hacia abajo ───────────────────────────────────────────────
func _test_two_jets_down_rises() -> void:
	var body := _make_body()

	# Jets con la tobera mirando hacia abajo: el escape sale por -Y, así que
	# thrust_direction() (que es la FUERZA, no el escape) apunta a +Y y el
	# cuerpo debe subir. +90° alrededor de X lleva -Z a +Y.
	var down_basis := Basis(Vector3(1, 0, 0), deg_to_rad(90.0))

	var configs: Array = [
		PartConfig.make(380, Vector3i(1, 0, 0)),
		PartConfig.make(380, Vector3i(-1, 0, 0)),
	]
	var provs: Array = BlockRegistry.build_for(configs, body, Vector3.ZERO, PartData.MICRO_CELL_SIZE, null)
	if provs.size() != 2:
		_fail("build_for devolvió %d providers para 2 jets" % provs.size())
		body.queue_free()
		return

	# Montajes simétricos ±0.5 m en X: los pares de las dos fuerzas se cancelan y
	# el Δv medido es lineal puro.
	provs[0].local_pos = Vector3(0.5, 0.0, 0.0)
	provs[0].local_basis = down_basis
	provs[1].local_pos = Vector3(-0.5, 0.0, 0.0)
	provs[1].local_basis = down_basis

	await _settle(body)
	var before: Vector3 = body.linear_velocity
	var check_dir: Vector3 = provs[0].thrust_direction()
	if check_dir.y < 0.5:
		_fail("El jet rotado no empuja hacia arriba (dir.y=%.2f)" % check_dir.y)
	for i in 30:
		BlockRegistry.tick_all(provs, 1.0 / 60.0, _state(body, 1.0))
		await physics_frame
	var dv: Vector3 = body.linear_velocity - before

	_check("2 jets hacia abajo hacen subir el cuerpo (Δv.y=%.3f m/s)" % dv.y, dv.y > 0.5)
	body.queue_free()

# ─── 4. Cohete 382 degrada con la velocidad ────────────────────────────────
func _test_rocket_speed_falloff() -> void:
	var body_slow := _make_body()
	var body_fast := _make_body()

	var prov_slow: ForceProvider = _new_provider(382)
	prov_slow.chassis = body_slow
	prov_slow.local_pos = Vector3.ZERO
	prov_slow.local_basis = Basis.IDENTITY

	var prov_fast: ForceProvider = _new_provider(382)
	prov_fast.chassis = body_fast
	prov_fast.local_pos = Vector3.ZERO
	prov_fast.local_basis = Basis.IDENTITY

	await _settle(body_slow)
	await _settle(body_fast)

	# El cohete empuja hacia -Z, así que una velocidad inicial -Z es "a favor".
	body_slow.linear_velocity = Vector3(0.0, 0.0, -5.0)
	body_fast.linear_velocity = Vector3(0.0, 0.0, -65.0)   # curve_speed = 70
	var speed_slow: float = body_slow.linear_velocity.length()
	var speed_fast: float = body_fast.linear_velocity.length()

	var before_slow: Vector3 = body_slow.linear_velocity
	var before_fast: Vector3 = body_fast.linear_velocity

	for i in 10:
		prov_slow.apply(1.0 / 60.0, _state(body_slow, 1.0))
		prov_fast.apply(1.0 / 60.0, _state(body_fast, 1.0))
		await physics_frame

	var dv_slow: float = (body_slow.linear_velocity - before_slow).length()
	var dv_fast: float = (body_fast.linear_velocity - before_fast).length()
	var ratio: float = dv_fast / dv_slow if dv_slow > 0.0001 else 0.0

	_check("El cohete 382 acelera a %.0f m/s (Δv=%.3f m/s)" % [speed_slow, dv_slow], dv_slow > 0.1)
	_check("El cohete 382 acelera MENOS a %.0f m/s (Δv=%.3f m/s, ratio=%.2f)" % [speed_fast, dv_fast, ratio],
		dv_fast < dv_slow * 0.5)

	# Sin acelerador el cohete se apaga (diferencia con la hélice 383).
	if body_slow.is_inside_tree():
		var before_off: Vector3 = body_slow.linear_velocity
		for i in 10:
			prov_slow.apply(1.0 / 60.0, _state(body_slow, 0.0))
			await physics_frame
		var dv_off: float = (body_slow.linear_velocity - before_off).length()
		_check("El cohete 382 se apaga sin throttle (|Δv|=%.4f m/s)" % dv_off, dv_off < 0.05)

	body_slow.queue_free()
	body_fast.queue_free()

# ─── 5. Thruster 384 sin throttle ──────────────────────────────────────────
func _test_thruster_without_throttle() -> void:
	var body := _make_body()
	var prov: ForceProvider = _new_provider(384)
	prov.chassis = body
	prov.local_pos = Vector3.ZERO
	# Apuntar hacia arriba para que el signo del Δv sea inequívoco.
	# Apuntar hacia arriba para que el signo del Δv sea inequívoco: +90° en X
	# manda -Z a +Y.
	prov.local_basis = Basis(Vector3(1, 0, 0), deg_to_rad(90.0))
	await _settle(body)
	if prov.thrust_direction().y < 0.5:
		_fail("El thruster no apunta hacia arriba (dir.y=%.2f)" % prov.thrust_direction().y)

	var before: Vector3 = body.linear_velocity
	for i in 30:
		# throttle = 0 explícito: el thruster de maniobra no debe mirarlo.
		prov.apply(1.0 / 60.0, _state(body, 0.0))
		await physics_frame
	var dv: Vector3 = body.linear_velocity - before

	_check("Thruster 384 empuja SIN throttle (Δv.y=%.3f m/s)" % dv.y, dv.y > 0.1)
	_check("Thruster 384 reporta activo", bool(prov.get_telemetry().get("active", false)))
	body.queue_free()

# ─── Helpers ───────────────────────────────────────────────────────────────
func _new_provider(part_type: int):
	# build_for exige un chasis no nulo; usamos un dummy que nunca entra al
	# árbol (sólo sirve para que el provider se construya).
	var dummy := RigidBody3D.new()
	var configs: Array = [PartConfig.make(part_type, Vector3i.ZERO)]
	var provs: Array = BlockRegistry.build_for(
		configs, dummy, Vector3.ZERO, PartData.MICRO_CELL_SIZE, null)
	dummy.free()
	return provs[0] if not provs.is_empty() else null

func _make_body() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = MASS
	body.gravity_scale = 0.0
	body.can_sleep = false
	# DAMP_MODE_REPLACE + 0 elimina el damping por defecto del proyecto: sin
	# esto las medidas de Δv a 65 m/s quedarían contaminadas por la fricción.
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = 0.0
	root.add_child(body)
	return body

## Jolt ignora apply_force fuera del espacio físico: hay que esperar dos frames
## tras add_child antes de tocar nada.
func _settle(body: RigidBody3D) -> void:
	await physics_frame
	await physics_frame
	if not body.is_inside_tree():
		_fail("El cuerpo de prueba no entró al árbol")

func _state(body: RigidBody3D, throttle: float, steer: float = 0.0) -> Dictionary:
	var b: Basis = body.global_transform.basis
	var fwd: float = -b.z.dot(Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z).normalized()) \
		if body.linear_velocity.length() > 0.01 else 0.0
	return {
		"delta": 1.0 / 60.0,
		"speed": fwd * body.linear_velocity.length(),
		"speed_abs": body.linear_velocity.length(),
		"velocity": body.linear_velocity,
		"up": b.y,
		"forward": -b.z,
		"throttle": throttle,
		"steer": steer,
		"brake": 0.0,
	}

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
		print("\n[PASS] T1 Propulsion OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)
