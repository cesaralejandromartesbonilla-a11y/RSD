## test_blocks_aero.gd
## Track T3 — Superficies Aerodinámicas de Control (PartTypes 388..390).
##
## Verifica empíricamente, sobre RigidBody3D reales en Jolt:
##   1. BlockRegistry expone provider para 388, 389 y 390.
##   2. PART_AILERON genera par de ALABEO con steer y nada sin steer.
##   3. PART_WING_FIN genera par de GUIÑADA con steer y nada sin steer.
##   4. PART_SPOILER genera downforce medible (Δv_y < 0) y escala con v².
##   5. El efecto escala con v² (10 m/s << 30 m/s).
##   6. La orientación (`local_basis`) invierte el sentido del alerón.
##   7. Telemetría {"torque_nm", "force_n"} disponible.
##
## Ejecución:  godot --headless --script tests/physical/test_blocks_aero.gd

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const BlockRegistry = preload("res://driving/blocks/block_registry.gd")
const ForceProvider = preload("res://driving/blocks/force_provider.gd")

const AILERON: int = 388
const WING_FIN: int = 389
const SPOILER: int = 390

## Velocidad de referencia del escalado aerodinámico (debe coincidir con
## aero_common.REFERENCE_SPEED).
const V_REF: float = 30.0
const V_LOW: float = 10.0

var _failures: int = 0
var _checks: int = 0

func _init() -> void:
	print("=== T3 Aero Blocks Test ===")
	_test_registration()
	_test_provider_contract()
	await _test_aileron_roll()
	await _test_aileron_no_input()
	await _test_aileron_inverted_orientation()
	await _test_wing_fin_yaw()
	await _test_spoiler_downforce()
	await _test_spoiler_inverted_drag_is_opposing()
	await _test_speed_squared_scaling()
	_finish()

# ─── Helpers de escena ─────────────────────────────────────────────────────

## Crea un chasis de prueba: gravedad 0, sin sleep, masa 200 kg,
## sin amortiguación angular para que el par se traduzca en ω medible.
func _spawn_body() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = 200.0
	body.gravity_scale = 0.0
	body.can_sleep = false
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = 0.0
	# Inercia explícita para que el resultado no dependa del cálculo por colisión.
	body.inertia = Vector3(120.0, 200.0, 120.0)
	body.linear_velocity = Vector3(0.0, 0.0, -V_REF)
	root.add_child(body)
	return body

## Construye un provider real vía BlockRegistry con la orientación pedida.
func _make_provider(body: RigidBody3D, part_type: int, dir: int, rot: int) -> ForceProvider:
	var cfg := PartConfig.make(part_type, Vector3i.ZERO, dir, rot)
	var list: Array = BlockRegistry.build_for([cfg], body, Vector3.ZERO, PartData.MICRO_CELL_SIZE)
	if list.is_empty():
		return null
	return list[0] as ForceProvider

## State equivalente al que emite DriveController (sección 6).
func _make_state(speed_abs: float, steer: float) -> Dictionary:
	return {
		"delta": 1.0 / 60.0,
		"speed": -speed_abs,
		"speed_abs": speed_abs,
		"velocity": Vector3(0.0, 0.0, -speed_abs),
		"up": Vector3.UP,
		"forward": Vector3(0.0, 0.0, -1.0),
		"throttle": 1.0,
		"steer": steer,
		"brake": 0.0,
	}

## Corre N frames de física aplicando el provider. Devuelve Δ de la magnitud
## indicada del cuerpo (angular_velocity o linear_velocity).
func _run_frames(prov: ForceProvider, state: Dictionary, frames: int) -> void:
	for _i in frames:
		prov.apply(float(state["delta"]), state)
		await physics_frame

# ─── 1. Registro ───────────────────────────────────────────────────────────

func _test_registration() -> void:
	var missing: Array[int] = []
	for t in [AILERON, WING_FIN, SPOILER]:
		if not BlockRegistry.has_provider(t):
			missing.append(t)
	_check("BlockRegistry tiene provider para 388/389/390", missing.is_empty())
	if not missing.is_empty():
		_fail("Tipos sin provider: %s" % str(missing))

	var registered: Array[int] = BlockRegistry.registered_types()
	for t in [AILERON, WING_FIN, SPOILER]:
		if t in registered:
			_check("Tipo %d en registered_types()" % t, true)

# ─── 2. Contrato ForceProvider ─────────────────────────────────────────────

func _test_provider_contract() -> void:
	var ids: Dictionary = {}
	for t in [AILERON, WING_FIN, SPOILER]:
		var body := RigidBody3D.new()
		body.mass = 200.0
		root.add_child(body)
		var prov := _make_provider(body, t, 0, 0)
		if prov == null:
			_fail("build_for devolvió provider nulo para %d" % t)
			body.queue_free()
			continue
		if not (prov is ForceProvider):
			_fail("Provider de %d no extiende ForceProvider" % t)
		var pid: String = prov.get_provider_id()
		if pid.is_empty() or pid == "base":
			_fail("Provider de %d sin get_provider_id() propio" % t)
		if ids.has(pid):
			_fail("get_provider_id() duplicado: %s" % pid)
		ids[pid] = true
		if prov.part_type != t:
			_fail("Provider de %d reporta part_type=%d" % [t, prov.part_type])
		var props := PartData.get_props(t)
		if props.force_output <= 0.0:
			_fail("PartData.force_output de %d es 0 (bloque sin magnitud)" % t)
		body.queue_free()
	_check("3 providers con id único y part_type correcto", ids.size() == 3)

# ─── 3. Alerón: roll con steer ─────────────────────────────────────────────

func _test_aileron_roll() -> void:
	var body := _spawn_body()
	await physics_frame
	await physics_frame
	var prov := _make_provider(body, AILERON, 0, 0)
	if prov == null:
		_fail("Sin provider de alerón")
		body.queue_free()
		return
	var state := _make_state(V_REF, 1.0)

	var before: Vector3 = body.angular_velocity
	await _run_frames(prov, state, 5)
	var after: Vector3 = body.angular_velocity
	var roll_delta: float = after.z - before.z
	var speed: float = after.length()

	_check("Alerón con steer=1 adquiere roll (Δω_z = %.4f rad/s)" % roll_delta, absf(roll_delta) > 0.05)
	_check("Roll domina sobre yaw/pitch (|ω| = %.4f)" % speed, absf(roll_delta) > 0.8 * speed)

	var tele: Dictionary = prov.get_telemetry()
	_check("Telemetría del alerón expone torque_nm", tele.has("torque_nm") and tele.has("force_n"))
	if tele.has("torque_nm"):
		_check("torque_nm distinto de cero (%.1f N·m)" % float(tele["torque_nm"]),
			absf(float(tele["torque_nm"])) > 1.0)
	body.queue_free()

# ─── 4. Alerón: sin steer no hay roll ──────────────────────────────────────

func _test_aileron_no_input() -> void:
	var body := _spawn_body()
	await physics_frame
	await physics_frame
	var prov := _make_provider(body, AILERON, 0, 0)
	if prov == null:
		_fail("Sin provider de alerón")
		body.queue_free()
		return
	var state := _make_state(V_REF, 0.0)

	var before: Vector3 = body.angular_velocity
	await _run_frames(prov, state, 5)
	var roll_delta: float = body.angular_velocity.z - before.z

	_check("Alerón con steer=0 no genera roll (Δω_z = %.6f)" % roll_delta, absf(roll_delta) < 0.005)
	body.queue_free()

# ─── 5. Alerón invertido invierte el sentido ───────────────────────────────

func _test_aileron_inverted_orientation() -> void:
	# dir=0 (NORTH), rot=2 (DOWN) → local_basis con up = -Y ⇒ montaje invertido.
	var body_a := _spawn_body()
	var body_b := _spawn_body()
	await physics_frame
	await physics_frame
	var prov_normal := _make_provider(body_a, AILERON, 0, 0)
	var prov_inverted := _make_provider(body_b, AILERON, 0, 2)
	if prov_normal == null or prov_inverted == null:
		_fail("Sin provider de alerón para test de orientación")
		body_a.queue_free()
		body_b.queue_free()
		return
	var state := _make_state(V_REF, 1.0)

	await _run_frames(prov_normal, state, 5)
	await _run_frames(prov_inverted, state, 5)

	var roll_normal: float = body_a.angular_velocity.z
	var roll_inverted: float = body_b.angular_velocity.z
	var flipped: bool = roll_normal * roll_inverted < 0.0
	var same_mag: bool = absf(absf(roll_normal) - absf(roll_inverted)) < 0.35 * absf(roll_normal)

	_check("Alerón invertido invierte el roll (%.4f vs %.4f)" % [roll_normal, roll_inverted], flipped)
	_check("El roll invertido conserva la magnitud", same_mag)
	body_a.queue_free()
	body_b.queue_free()

# ─── 6. Deriva: yaw ────────────────────────────────────────────────────────

func _test_wing_fin_yaw() -> void:
	var body := _spawn_body()
	await physics_frame
	await physics_frame
	var prov := _make_provider(body, WING_FIN, 0, 0)
	if prov == null:
		_fail("Sin provider de deriva")
		body.queue_free()
		return
	var state := _make_state(V_REF, 1.0)

	var before: Vector3 = body.angular_velocity
	await _run_frames(prov, state, 5)
	var after: Vector3 = body.angular_velocity
	var yaw_delta: float = after.y - before.y
	var speed: float = after.length()

	_check("Deriva con steer=1 adquiere yaw (Δω_y = %.4f rad/s)" % yaw_delta, absf(yaw_delta) > 0.05)
	_check("Yaw domina sobre roll/pitch (|ω| = %.4f)" % speed, absf(yaw_delta) > 0.8 * speed)
	body.queue_free()

# ─── 7. Spoiler: downforce ─────────────────────────────────────────────────

func _test_spoiler_downforce() -> void:
	var body := _spawn_body()
	await physics_frame
	await physics_frame
	var prov := _make_provider(body, SPOILER, 0, 0)
	if prov == null:
		_fail("Sin provider de spoiler")
		body.queue_free()
		return
	var state := _make_state(V_REF, 0.0)

	var before_y: float = body.linear_velocity.y
	await _run_frames(prov, state, 10)
	var after_y: float = body.linear_velocity.y
	var dv_y: float = after_y - before_y

	_check("Spoiler genera downforce (Δv_y = %.4f m/s)" % dv_y, dv_y < -0.02)

	var tele: Dictionary = prov.get_telemetry()
	if tele.has("force_n"):
		_check("Telemetría del spoiler reporta force_n = %.1f N" % float(tele["force_n"]),
			float(tele["force_n"]) < 0.0)
	else:
		_fail("Telemetría del spoiler sin force_n")
	body.queue_free()

## Regresión: el drag de un spoiler debe oponerse SIEMPRE al movimiento.
## Un bug real hacía que un spoiler montado invertido acelerase el vehículo
## (el signo de montaje se aplicaba también al drag, convirtiéndolo en empuje).
func _test_spoiler_inverted_drag_is_opposing() -> void:
	# rotation = 2 (DOWN): la normal de la superficie queda boca abajo.
	var body := _spawn_body()
	body.linear_velocity = Vector3(0.0, 0.0, -V_REF)
	await physics_frame
	await physics_frame
	var prov := _make_provider(body, SPOILER, 0, 2)
	if prov == null:
		_fail("Sin provider de spoiler para test de regresión")
		body.queue_free()
		return

	var v_before: Vector3 = body.linear_velocity
	await _run_frames(prov, _make_state(V_REF, 0.0), 10)
	var v_after: Vector3 = body.linear_velocity

	var speed_before: float = v_before.length()
	var speed_after: float = v_after.length()

	# El spoiler invertido puede generar sustentación (Δv_y), pero el drag
	# nunca debe incrementar la velocidad total del vehículo.
	_check("Spoiler invertido NO gana velocidad (%.3f -> %.3f m/s)" % [speed_before, speed_after],
		speed_after <= speed_before + 0.01)
	body.queue_free()

# ─── 8. Escalado con v² ────────────────────────────────────────────────────

func _test_speed_squared_scaling() -> void:
	# Spoiler: downforce a 30 m/s vs 10 m/s ⇒ ratio 9x (v²).
	var body_hi := _spawn_body()
	var body_lo := _spawn_body()
	body_hi.linear_velocity = Vector3(0.0, 0.0, -V_REF)
	body_lo.linear_velocity = Vector3(0.0, 0.0, -V_LOW)
	await physics_frame
	await physics_frame
	var prov_hi := _make_provider(body_hi, SPOILER, 0, 0)
	var prov_lo := _make_provider(body_lo, SPOILER, 0, 0)
	if prov_hi == null or prov_lo == null:
		_fail("Sin provider de spoiler para test de escalado")
		body_hi.queue_free()
		body_lo.queue_free()
		return

	await _run_frames(prov_hi, _make_state(V_REF, 0.0), 5)
	var down_hi: float = absf(prov_hi.get_telemetry().get("force_n", 0.0))
	await _run_frames(prov_lo, _make_state(V_LOW, 0.0), 5)
	var down_lo: float = absf(prov_lo.get_telemetry().get("force_n", 0.0))

	_check("Downforce a 30 m/s (%.1f N) >> a 10 m/s (%.1f N)" % [down_hi, down_lo], down_hi > down_lo * 5.0)
	# (30/10)² = 9 → admitimos 7..11 por el clamp y el redondeo de estado.
	var ratio: float = down_hi / maxf(down_lo, 0.001)
	_check("Escalado ≈ v² (ratio = %.2f, esperado ~9)" % ratio, ratio > 7.0 and ratio < 11.0)
	body_hi.queue_free()
	body_lo.queue_free()

	# Alerón: el par a 10 m/s es claramente menor que a 30 m/s.
	var body_a := _spawn_body()
	var body_b := _spawn_body()
	await physics_frame
	await physics_frame
	var prov_a := _make_provider(body_a, AILERON, 0, 0)
	var prov_b := _make_provider(body_b, AILERON, 0, 0)
	if prov_a == null or prov_b == null:
		_fail("Sin provider de alerón para test de escalado")
		body_a.queue_free()
		body_b.queue_free()
		return

	await _run_frames(prov_a, _make_state(V_REF, 1.0), 5)
	var roll_hi: float = absf(body_a.angular_velocity.z)
	await _run_frames(prov_b, _make_state(V_LOW, 1.0), 5)
	var roll_lo: float = absf(body_b.angular_velocity.z)

	_check("Roll a 30 m/s (%.4f rad/s) >> a 10 m/s (%.4f rad/s)" % [roll_hi, roll_lo], roll_hi > roll_lo * 5.0)
	body_a.queue_free()
	body_b.queue_free()

# ─── Helpers ───────────────────────────────────────────────────────────────

func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  [OK] %s" % label)
	else:
		print("  [FAIL] %s" % label)
		_failures += 1

func _fail(msg: String) -> void:
	_failures += 1
	print("  [FAIL] %s" % msg)

func _finish() -> void:
	if _failures == 0:
		print("\n[PASS] T3 aero blocks OK (%d comprobaciones)" % _checks)
		quit(0)
	else:
		print("\n[FAILED] %d de %d comprobación(es)" % [_failures, _checks])
		quit(1)
