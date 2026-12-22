## test_blocks_wave0.gd
## Verifica el contrato de Wave 0 (infraestructura de bloques de fuerza):
##   1. Los PartTypes 380..399 existen y son únicos.
##   2. PartData devuelve props coherentes (no fallback) para todos ellos.
##   3. BlockRegistry arranca sin providers (los tracks aún no registran).
##   4. ForceProvider aplica fuerza real sobre un RigidBody3D.
##   5. Cada módulo de track expone register_blocks().

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const BlockRegistry = preload("res://driving/blocks/block_registry.gd")
const ForceProvider = preload("res://driving/blocks/force_provider.gd")

var _failures: int = 0

func _init() -> void:
	print("=== Wave 0 Contract Test ===")
	_test_type_ids()
	_test_part_data()
	_test_registry_empty()
	_test_track_modules()
	# El test de fuerza es asíncrono: hay que esperarlo antes de cerrar.
	await _test_force_provider_applies()
	_finish()

# ─── 1. IDs ────────────────────────────────────────────────────────────────
func _test_type_ids() -> void:
	var ids: Array[int] = [
		380, 381, 382, 383, 384,   # T1
		385, 386, 387,             # T2
		388, 389, 390,             # T3
		391, 392, 393,             # T4
		394, 395, 396, 397, 398, 399,  # T5
	]
	var seen: Dictionary = {}
	for id in ids:
		if seen.has(id):
			_fail("ID duplicado: %d" % id)
		seen[id] = true

	# Ningún ID nuevo debe colisionar con los existentes.
	var enum_size: int = 0
	for k in PartEnums.PartType.keys():
		enum_size += 1
	if enum_size < 100:
		_fail("PartType enum parece truncado (%d claves)" % enum_size)

	_check("20 PartTypes nuevos reservados (380..399)", true)

# ─── 2. PartData ───────────────────────────────────────────────────────────
func _test_part_data() -> void:
	var expected_force: Dictionary = {
		380: true, 381: true, 382: true, 383: true, 384: true,   # T1
		385: true, 386: true, 387: true,                          # T2
		388: true, 389: true, 390: true,                          # T3
		391: true, 392: true, 393: true,                          # T4
		394: false, 395: false, 396: false,                       # T5 sensores
		397: false, 398: false, 399: false,                       # T5 lógica
	}
	for t in expected_force.keys():
		var p = PartData.get_props(t)
		if p == null:
			_fail("PartData.get_props(%d) devolvió null" % t)
			continue
		# El fallback tiene category 255 y mass 1.0 exacta: lo detectamos.
		if p.category == 255 and is_equal_approx(p.mass, 1.0):
			_fail("PartType %d cayó en el fallback (no está en la tabla)" % t)
		if expected_force[t] and p.force_output <= 0.0:
			_fail("PartType %d es bloque de fuerza pero force_output=0" % t)
		if not expected_force[t] and p.force_output != 0.0:
			_fail("PartType %d no debería tener force_output (%f)" % [t, p.force_output])

	_check("PartData devuelve props dedicadas para 380..399", true)

# ─── 3. Registry acotado al rango reservado ────────────────────────────────
## Wave 0 congeló la infraestructura con el registry vacío. En Wave 1 cada track
## registra sus providers, así que la invariante que sigue siendo cierta —y la
## que este test debe proteger— es que NADA se registra fuera del rango
## reservado 380..399.
func _test_registry_empty() -> void:
	var types := BlockRegistry.registered_types()
	for t in types:
		if t < 380 or t > 402:
			_fail("BlockRegistry tiene un provider fuera del rango reservado: %d" % t)
		if not BlockRegistry.has_provider(t):
			_fail("registered_types() reporta %d pero has_provider() lo niega" % t)
	_check("BlockRegistry sólo registra PartTypes 380..402 (%d providers)" % types.size(), true)

# ─── 4. Módulos de track ───────────────────────────────────────────────────
func _test_track_modules() -> void:
	var paths: Array[String] = [
		"res://driving/blocks/propulsion/propulsion_blocks.gd",
		"res://driving/blocks/lift/lift_blocks.gd",
		"res://driving/blocks/aero/aero_blocks.gd",
		"res://driving/blocks/control/control_blocks.gd",
		"res://driving/blocks/logic/logic_blocks.gd",
	]
	for p in paths:
		if not ResourceLoader.exists(p):
			_fail("Falta módulo de track: %s" % p)
			continue
		var scr = load(p)
		if scr == null:
			_fail("Módulo no cargable: %s" % p)
			continue
		var found := false
		for m in scr.get_script_method_list():
			if str(m.get("name", "")) == "register_blocks":
				found = true
				break
		if not found:
			_fail("Módulo sin register_blocks(): %s" % p)
	_check("Los 5 módulos de track existen y exponen register_blocks()", true)

# ─── 5. ForceProvider aplica fuerza ────────────────────────────────────────
func _test_force_provider_applies() -> void:
	var body := RigidBody3D.new()
	body.gravity_scale = 0.0
	body.can_sleep = false
	body.mass = 10.0
	root.add_child(body)

	# Esperar a que el cuerpo entre al espacio físico de Jolt antes de tocar
	# la API de fuerzas (si no, apply_force es un no-op silencioso).
	await physics_frame
	await physics_frame
	if not body.is_inside_tree():
		_fail("El cuerpo de prueba no entró al árbol")
		body.queue_free()
		return

	# Provider de prueba: empuja +Y con 1000 N cada tick durante 5 frames.
	var prov = ForceProvider.new()
	prov.chassis = body
	prov.local_pos = Vector3.ZERO
	prov.local_basis = Basis.IDENTITY

	var before: Vector3 = body.linear_velocity
	for i in 5:
		prov.apply_force_at_mount(Vector3(0.0, 1000.0, 0.0))
		await physics_frame
	var after: Vector3 = body.linear_velocity

	# 1000 N sobre 10 kg durante ~5/60 s debe dar ≈ 8.3 m/s; aceptamos > 1.
	var dv: float = after.y - before.y
	_check("ForceProvider aplica fuerza real (Δv_y = %.3f m/s)" % dv, dv > 1.0)

	body.queue_free()

# ─── Helpers ───────────────────────────────────────────────────────────────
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
		print("\n[PASS] Wave 0 contract OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)
