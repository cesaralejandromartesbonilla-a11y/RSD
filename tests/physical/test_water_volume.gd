## test_water_volume.gd — F1 del Sistema de Agua.
##
## Verifica el contrato de `water_volume.gd` (§3 del documento semilla):
##   1. Sobre la superficie: depth ≈ 0, is_underwater = false.
##   2. 1 m bajo la superficie: depth ≈ 1.0, is_underwater = true.
##   3. 1 m sobre la superficie: depth ≈ -1.0, is_underwater = false.
##   4. Fuera del AABB: valid = false.
##   5. submerged_fraction de un AABB medio sumergido ≈ 0.5.
##   6. find_for localiza el volumen desde un nodo hijo.
##   7. Contrato de compatibilidad: sin perfil / sin volumen, valid = false.
##
## Estilo test_blocks_wave0.gd: SceneTree + _check/_fail + quit(0/1).

extends SceneTree

const WaterVolumeScript = preload("res://water/water_volume.gd")
const WaterProfileScript = preload("res://water/water_profile.gd")
const WaterQueryScript = preload("res://water/water_query.gd")

const EPS := 0.001

var _failures: int = 0
var _volume = null

func _init() -> void:
	print("=== Water Volume (F1) Test ===")
	_build_scene()

	# `root` (el Window del SceneTree) no está dentro del árbol mientras corre
	# `_init()`: añadir el volumen con `add_child()` sólo ENCOLA `_enter_tree()`,
	# que se dispara al arrancar el bucle, en el primer frame. Sin esta espera el
	# volumen no está en el grupo "water" y `find_for()` recorre una lista vacía.
	# En runtime un volumen siempre ha vivido al menos un frame antes de que
	# alguien consulte el agua, así que esto refleja la realidad, no la evita.
	await process_frame

	_test_surface()
	_test_underwater()
	_test_above()
	_test_outside_bounds()
	_test_submerged_fraction()
	_test_find_for()
	_test_compatibility_without_profile()
	_test_persistence_roundtrip()

	_finish()

# ─── Escena ────────────────────────────────────────────────────────────────
## Volumen 120×40×120 con la lámina en y = 0, centrado en el origen XZ.
## El footprint de 120 m deja puntos a 200 m fuera del AABB, así que el caso
## `valid = false` es real y no un artefacto del test.
func _build_scene() -> void:
	_volume = WaterVolumeScript.new()
	_volume.name = "TestWaterVolume"
	var prof = WaterProfileScript.new()
	prof.level_y = 0.0
	_volume.profile = prof
	root.add_child(_volume)
	_volume.configure_box(Vector3.ZERO, Vector3(120.0, 40.0, 120.0))

# ─── 1. Superficie ─────────────────────────────────────────────────────────
func _test_surface() -> void:
	var q = _volume.query_at(Vector3(0.0, 0.0, 0.0))
	_check("Superficie: valid = true", q.valid)
	_check("Superficie: depth ≈ 0 (%.4f)" % q.depth, absf(q.depth) < EPS)
	_check("Superficie: is_underwater = false", not q.is_underwater)
	_check("Superficie: surface_y == 0.0 (%.4f)" % q.surface_y, absf(q.surface_y) < EPS)
	_check("Superficie: is_dangerous = false", not q.is_dangerous)

# ─── 2. Bajo la superficie ─────────────────────────────────────────────────
func _test_underwater() -> void:
	var q = _volume.query_at(Vector3(0.0, -1.0, 0.0))
	_check("1 m bajo: valid = true", q.valid)
	_check("1 m bajo: depth ≈ 1.0 (%.4f)" % q.depth, absf(q.depth - 1.0) < EPS)
	_check("1 m bajo: is_underwater = true", q.is_underwater)
	_check("1 m bajo: is_submerged = true", _volume.is_submerged(Vector3(0.0, -1.0, 0.0)))

# ─── 3. Sobre la superficie ────────────────────────────────────────────────
func _test_above() -> void:
	var q = _volume.query_at(Vector3(0.0, 1.0, 0.0))
	_check("1 m sobre: depth ≈ -1.0 (%.4f)" % q.depth, absf(q.depth + 1.0) < EPS)
	_check("1 m sobre: is_underwater = false", not q.is_underwater)
	_check("1 m sobre: is_submerged = false", not _volume.is_submerged(Vector3(0.0, 1.0, 0.0)))

# ─── 4. Fuera del volumen ──────────────────────────────────────────────────
## La contención es SÓLO horizontal (decisión A del contrato F1): un punto es
## válido si su XZ cae dentro de la huella, con independencia de la Y. Por eso
## "fuera del volumen" significa fuera de la huella, no bajo el fondo de la
## caja. La Y sigue participando en `depth` (y por tanto en `is_submerged`),
## pero nunca en `valid`.
func _test_outside_bounds() -> void:
	var far = _volume.query_at(Vector3(200.0, -1.0, 0.0))
	_check("200 m en X: valid = false", not far.valid)
	var far_z = _volume.query_at(Vector3(0.0, -1.0, -200.0))
	_check("200 m en Z: valid = false", not far_z.valid)

	# Bajo el fondo de la caja pero DENTRO de la huella: sigue siendo válido.
	# `size.y` acota `submerged_fraction`, no la validez del punto.
	var below = _volume.query_at(Vector3(0.0, -41.0, 0.0))
	_check("Bajo el fondo pero dentro de la huella: valid = true", below.valid)
	_check("Bajo el fondo: depth = 41.0 (%.4f)" % below.depth, absf(below.depth - 41.0) < EPS)
	_check("Bajo el fondo: is_underwater = true", below.is_underwater)

	# Justo en el borde de la huella (60 m de semiancho) sigue dentro; más allá no.
	var edge_in = _volume.query_at(Vector3(59.9, -1.0, 0.0))
	_check("Dentro del borde (59.9 m): valid = true", edge_in.valid)
	var edge_out = _volume.query_at(Vector3(60.1, -1.0, 0.0))
	_check("Fuera del borde (60.1 m): valid = false", not edge_out.valid)

# ─── 5. submerged_fraction ─────────────────────────────────────────────────
func _test_submerged_fraction() -> void:
	# AABB de 2 m de alto con la mitad bajo la superficie (y = 0).
	var half := AABB(Vector3(-1.0, -1.0, -1.0), Vector3(2.0, 2.0, 2.0))
	var f: float = _volume.submerged_fraction(half)
	_check("AABB medio sumergido: fracción ≈ 0.5 (%.4f)" % f, absf(f - 0.5) < EPS)

	var dry := AABB(Vector3(-1.0, 5.0, -1.0), Vector3(2.0, 2.0, 2.0))
	_check("AABB seco: fracción == 0.0", is_zero_approx(_volume.submerged_fraction(dry)))

	var deep := AABB(Vector3(-1.0, -5.0, -1.0), Vector3(2.0, 2.0, 2.0))
	_check("AABB totalmente sumergido: fracción == 1.0", is_equal_approx(_volume.submerged_fraction(deep), 1.0))

# ─── 6. find_for ───────────────────────────────────────────────────────────
func _test_find_for() -> void:
	# Un nodo cualquiera dentro del volumen (bajo la lámina).
	var probe := Node3D.new()
	probe.name = "ProbeBody"
	root.add_child(probe)
	probe.global_position = Vector3(0.0, -5.0, 0.0)

	var found = WaterVolumeScript.find_for(probe)
	_check("find_for localiza el volumen desde un nodo dentro", found != null and found == _volume)

	# El mismo nodo, ahora a 200 m: fuera del AABB.
	probe.global_position = Vector3(200.0, -5.0, 0.0)
	var none = WaterVolumeScript.find_for(probe)
	_check("find_for devuelve null para un nodo fuera del volumen", none == null)

	probe.queue_free()

# ─── 7. Compatibilidad ─────────────────────────────────────────────────────
## El contrato de regresión exige que, sin agua útil, toda consulta sea
## inválida: el proveedor de flotación queda inerte y no empuja nada.
func _test_compatibility_without_profile() -> void:
	var bare = WaterVolumeScript.new()
	bare.name = "BareVolume"
	root.add_child(bare)
	var q = bare.query_at(Vector3.ZERO)
	_check("Volumen sin perfil: valid = false", not q.valid)
	_check("Volumen sin perfil: is_underwater = false", not q.is_underwater)
	_check("Volumen sin perfil: submerged_fraction == 0.0", is_zero_approx(bare.submerged_fraction(AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2)))))
	bare.queue_free()

# ─── 8. Serialización ──────────────────────────────────────────────────────
## El JSON del mapa debe reconstruir el mismo volumen (retrocompatible: un
## diccionario vacío no revienta).
func _test_persistence_roundtrip() -> void:
	_volume.profile.level_y = 12.5
	_volume.profile.is_dangerous = true
	_volume.profile.drag_linear = 2.75
	_volume.profile.current_velocity = Vector3(1.5, 0.0, -0.25)
	_volume.configure_box(Vector3(30.0, 0.0, -40.0), Vector3(80.0, 25.0, 60.0))
	_volume.invalidate_bounds()

	var d: Dictionary = _volume.to_dict()
	_check("to_dict incluye position/size/level_y/is_dangerous/profile",
		d.has("position") and d.has("size") and d.has("level_y") and d.has("is_dangerous") and d.has("profile"))

	var restored = WaterVolumeScript.new()
	restored.name = "RestoredVolume"
	root.add_child(restored)
	restored.apply_dict(d)

	var q = restored.query_at(Vector3(30.0, 10.5, -40.0))
	_check("Roundtrip: superficie restaurada en y = 12.5 (%.3f)" % q.surface_y, absf(q.surface_y - 12.5) < EPS)
	_check("Roundtrip: depth a 10.5 m ≈ 2.0 (%.3f)" % q.depth, absf(q.depth - 2.0) < EPS)
	_check("Roundtrip: is_dangerous preservado", q.is_dangerous)
	_check("Roundtrip: drag_linear preservado (%.2f)" % restored.profile.drag_linear, is_equal_approx(restored.profile.drag_linear, 2.75))
	_check("Roundtrip: current_velocity preservado", restored.profile.current_velocity.is_equal_approx(Vector3(1.5, 0.0, -0.25)))
	var fp: Vector2 = restored.get_footprint()
	_check("Roundtrip: footprint 80×60 (%.1f×%.1f)" % [fp.x, fp.y], absf(fp.x - 80.0) < EPS and absf(fp.y - 60.0) < EPS)

	# Retrocompatibilidad: diccionario vacío no debe fallar.
	var legacy = WaterVolumeScript.new()
	root.add_child(legacy)
	legacy.apply_dict({})
	var lq = legacy.query_at(Vector3(0.0, -1.0, 0.0))
	_check("JSON antiguo (sin clave de agua): carga con defaults sin error", lq.valid or lq.depth == 0.0)
	legacy.queue_free()

	restored.queue_free()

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
		print("\n[PASS] Water volume F1 contract OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)
