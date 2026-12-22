## test_blocks_lift.gd — Track T2 (Sustentación y Flotación)
##
## Verifica los PartTypes 385..387:
##   1. BlockRegistry.has_provider() para 385/386/387.
##   2. 4 hover sobre suelo plano se estabilizan cerca de la altura objetivo.
##   3. 1 globo (386) hace subir el cuerpo.
##   4. Hover sin suelo debajo NO aplica fuerza (cae libremente).
##   5. Buoyancy (387): sin agua no aplica fuerza; con agua aplica y escala
##      con la profundidad estimada.
##
## Estilo: extends SceneTree, _check/_fail, quit(0/1). Sin PASS hardcodeado.

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

const HOVER := 385
const BALLOON := 386
const BUOYANCY := 387

var _failures: int = 0

func _init() -> void:
	print("=== T2 Lift / Buoyancy Blocks Test ===")
	_test_registry()
	await _test_hover_equilibrium()
	await _test_hover_without_ground()
	await _test_balloon_rises()
	await _test_buoyancy_water()
	_finish()

# ─── 1. Registro ───────────────────────────────────────────────────────────
func _test_registry() -> void:
	_check("BlockRegistry.has_provider(385 PART_HOVER_BLOCK)", BlockRegistry.has_provider(HOVER))
	_check("BlockRegistry.has_provider(386 PART_AIR_BALLOON)", BlockRegistry.has_provider(BALLOON))
	_check("BlockRegistry.has_provider(387 PART_BUOYANCY_FLOAT)", BlockRegistry.has_provider(BUOYANCY))
	var types: Array[int] = BlockRegistry.registered_types()
	_check("registered_types() incluye 385,386,387", types.has(HOVER) and types.has(BALLOON) and types.has(BUOYANCY))

# ─── 2. Hover sobre suelo plano ────────────────────────────────────────────
func _test_hover_equilibrium() -> void:
	var ground := _make_ground(Vector3.ZERO)
	root.add_child(ground)

	# 4 bloques hover en las esquinas, montados a la misma altura que el CM.
	var configs: Array = [
		_make_config(HOVER, Vector3i(3, 0, 3)),
		_make_config(HOVER, Vector3i(-3, 0, 3)),
		_make_config(HOVER, Vector3i(3, 0, -3)),
		_make_config(HOVER, Vector3i(-3, 0, -3)),
	]

	var body := _make_chassis(500.0)
	root.add_child(body)
	# En _init el árbol aún no está arrancado: se usa position (local) para
	# no depender de get_global_transform() fuera del SceneTree.
	body.position = Vector3(0.0, 0.9, 0.0)

	# Jolt ignora apply_force fuera del espacio físico: esperar 2 frames.
	await physics_frame
	await physics_frame
	if not body.is_inside_tree():
		_fail("El chasis hover no entró al árbol")
		body.queue_free()
		ground.queue_free()
		return

	var providers: Array = BlockRegistry.build_for(
		configs, body, Vector3.ZERO, 1.0, null
	)
	_check("build_for crea 4 providers hover", providers.size() == 4)
	BlockRegistry.setup_all(providers, {})

	for i in 90:
		BlockRegistry.tick_all(providers, 1.0 / 60.0, {})
		await physics_frame

	var tel: Dictionary = BlockRegistry.collect_telemetry(providers)
	if tel.is_empty():
		_fail("Hover no reporta telemetría")
		body.queue_free()
		ground.queue_free()
		return

	var first_key: String = str(tel.keys()[0])
	var t: Dictionary = tel[first_key]
	var hover_dist: float = float(t.get("hover_dist", -1.0))
	var force_n: float = float(t.get("force_n", 0.0))
	var active: bool = bool(t.get("active", false))
	var y: float = body.global_position.y

	print("    hover_dist=%.3f force_n=%.1f active=%s y=%.3f vy=%.3f" % [
		hover_dist, force_n, str(active), y, body.linear_velocity.y
	])

	_check("Hover activo sobre suelo", active)
	_check("Hover aplica fuerza (%.1f N)" % force_n, force_n > 0.0)
	# Objetivo 0.9 m; el equilibrio real queda algo por debajo por el peso.
	_check("Altura estabilizada cerca del objetivo (%.3f m)" % hover_dist,
		hover_dist > 0.5 and hover_dist < 1.3)
	_check("No se hundió en el suelo (y=%.3f)" % y, y > 0.05)
	_check("No salió disparado (y=%.3f)" % y, y < 3.0)
	_check("Velocidad vertical contenida (vy=%.3f)" % body.linear_velocity.y,
		absf(body.linear_velocity.y) < 2.0)

	body.queue_free()
	ground.queue_free()
	await physics_frame

# ─── 3. Hover sin suelo ────────────────────────────────────────────────────
func _test_hover_without_ground() -> void:
	var configs: Array = [_make_config(HOVER, Vector3i.ZERO)]
	var body := _make_chassis(50.0)
	root.add_child(body)
	body.global_position = Vector3(400.0, 30.0, 400.0)  # lejos de todo suelo

	await physics_frame
	await physics_frame
	if not body.is_inside_tree():
		_fail("El chasis sin suelo no entró al árbol")
		body.queue_free()
		return

	var providers: Array = BlockRegistry.build_for(configs, body, Vector3.ZERO, 1.0, null)
	BlockRegistry.setup_all(providers, {})

	var y_start: float = body.global_position.y
	for i in 30:
		BlockRegistry.tick_all(providers, 1.0 / 60.0, {})
		await physics_frame

	var t: Dictionary = providers[0].get_telemetry()
	var active: bool = bool(t.get("active", true))
	var force_n: float = float(t.get("force_n", -1.0))
	var y_now: float = body.global_position.y

	print("    sin suelo: active=%s force_n=%.1f y %.2f -> %.2f" % [
		str(active), force_n, y_start, y_now
	])

	_check("Hover sin suelo NO está activo", not active)
	_check("Hover sin suelo NO aplica fuerza (%.1f N)" % force_n, is_zero_approx(force_n))
	_check("Sin suelo el cuerpo cae (%.2f -> %.2f)" % [y_start, y_now], y_now < y_start - 0.2)

	body.queue_free()
	await physics_frame

# ─── 4. Globo ──────────────────────────────────────────────────────────────
func _test_balloon_rises() -> void:
	var configs: Array = [_make_config(BALLOON, Vector3i.ZERO)]
	var body := _make_chassis(20.0)
	root.add_child(body)
	body.global_position = Vector3(-400.0, 10.0, -400.0)

	await physics_frame
	await physics_frame
	if not body.is_inside_tree():
		_fail("El chasis del globo no entró al árbol")
		body.queue_free()
		return

	var providers: Array = BlockRegistry.build_for(configs, body, Vector3.ZERO, 1.0, null)
	_check("build_for crea 1 provider globo", providers.size() == 1)
	BlockRegistry.setup_all(providers, {})

	var y_start: float = body.global_position.y
	for i in 40:
		BlockRegistry.tick_all(providers, 1.0 / 60.0, {})
		await physics_frame

	var t: Dictionary = providers[0].get_telemetry()
	var force_n: float = float(t.get("force_n", 0.0))
	var y_now: float = body.global_position.y
	var dy: float = y_now - y_start

	print("    globo: force_n=%.1f dy=%.3f vy=%.3f" % [force_n, dy, body.linear_velocity.y])

	_check("Globo reporta empuje constante (%.1f N)" % force_n, force_n > 0.0)
	_check("Globo activo siempre (sin raycast)", bool(t.get("active", false)))
	_check("El cuerpo sube con 1 globo (dy=%.3f m)" % dy, dy > 0.3)

	body.queue_free()
	await physics_frame

# ─── 5. Flotación ──────────────────────────────────────────────────────────
func _test_buoyancy_water() -> void:
	# (a) Sin agua: no debe aplicar fuerza.
	var configs: Array = [_make_config(BUOYANCY, Vector3i.ZERO)]
	var body := _make_chassis(40.0)

	# (b) Volumen de agua: Area3D con meta is_water, superficie en y = 0.
	var water := Area3D.new()
	water.name = "WaterVolume"
	water.set_meta("is_water", true)
	water.add_to_group("water")
	var wshape := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(40.0, 4.0, 40.0)
	wshape.shape = wbox
	wshape.position = Vector3(0.0, -2.0, 0.0)  # techo del agua en y = 0
	water.add_child(wshape)

	root.add_child(water)
	root.add_child(body)

	await physics_frame
	await physics_frame
	if not body.is_inside_tree():
		_fail("El chasis de flotación no entró al árbol")
		body.queue_free()
		water.queue_free()
		return

	var providers: Array = BlockRegistry.build_for(configs, body, Vector3.ZERO, 1.0, null)
	BlockRegistry.setup_all(providers, {})
	var prov = providers[0]

	# Fuera del agua (muy alto): inactivo.
	body.global_position = Vector3(200.0, 25.0, 200.0)
	await physics_frame
	prov.apply(1.0 / 60.0, {})
	var t_dry: Dictionary = prov.get_telemetry()
	_check("Buoyancy fuera del agua NO está activo", not bool(t_dry.get("active", true)))
	_check("Buoyancy fuera del agua NO aplica fuerza",
		is_zero_approx(float(t_dry.get("force_n", -1.0))))

	# Dentro del agua, apenas sumergido: superficie del agua en y = 0.
	body.global_position = Vector3(0.0, 0.20, 0.0)
	await physics_frame
	prov.apply(1.0 / 60.0, {})
	var t_shallow: Dictionary = prov.get_telemetry()
	var f_shallow: float = float(t_shallow.get("force_n", 0.0))

	# Más profundo: más fuerza.
	body.global_position = Vector3(0.0, -0.10, 0.0)
	await physics_frame
	prov.apply(1.0 / 60.0, {})
	var t_deep: Dictionary = prov.get_telemetry()
	var f_deep: float = float(t_deep.get("force_n", 0.0))

	print("    buoyancy: superficial active=%s f=%.1f | profundo active=%s f=%.1f" % [
		str(t_shallow.get("active", false)), f_shallow,
		str(t_deep.get("active", false)), f_deep
	])

	_check("Buoyancy sumergido está activo", bool(t_shallow.get("active", false)))
	_check("Buoyancy sumergido aplica fuerza (%.1f N)" % f_shallow, f_shallow > 0.0)
	_check("La fuerza escala con la profundidad (%.1f N > %.1f N)" % [f_deep, f_shallow],
		f_deep > f_shallow)

	body.queue_free()
	water.queue_free()
	await physics_frame

# ─── Helpers de escena ─────────────────────────────────────────────────────

func _make_config(part_type: int, pos: Vector3i) -> PartConfig:
	var c := PartConfig.new()
	c.part_type = part_type
	c.position = pos
	c.direction = 0
	c.rotation = 0
	return c

func _make_ground(at: Vector3) -> StaticBody3D:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	col.shape = box
	ground.add_child(col)
	# position (local) antes de entrar al árbol: global_position exige estar
	# dentro del SceneTree.
	ground.position = at + Vector3(0.0, -0.5, 0.0)  # superficie en y = at.y
	return ground

func _make_chassis(mass_kg: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "TestChassis"
	body.mass = mass_kg
	body.can_sleep = false
	body.gravity_scale = 1.0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 0.4, 0.6)
	col.shape = box
	body.add_child(col)
	return body

# ─── Assertions ────────────────────────────────────────────────────────────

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
		print("\n[PASS] T2 lift/buoyancy blocks OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)
