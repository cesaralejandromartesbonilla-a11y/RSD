## test_water_f3_waves.gd — Agua F3: oleaje dinámico opcional.
##
## Verifica:
##   1. Por defecto apagado: offset 0, normal UP, superficie plana (F1 intacto).
##   2. Fórmula de dos senos: amplitud acotada y valor cresta esperado.
##   3. El tiempo desplaza la fase.
##   4. Normal inclinada, normalizada y con Y > 0.
##   5. `query_at`/`depth`/`submerged_fraction` siguen la ola.
##   6. Sincronía visual: malla subdividida + ShaderMaterial con el MISMO reloj.
##   7. Serialización de `wave_direction` y retrocompatibilidad.

extends SceneTree

const WaterVolumeScript = preload("res://water/water_volume.gd")
const WaterProfileScript = preload("res://water/water_profile.gd")
const WaterWavesScript = preload("res://water/water_waves.gd")

const EPS := 0.001

var _failures: int = 0

func _init() -> void:
	print("=== Water F3 (waves) Test ===")
	_test_defaults()
	_test_formula()
	_test_time_phase()
	_test_normal()
	_test_query_and_depth()
	await _test_visual_sync()
	_test_roundtrip()
	_finish()

func _profile(enabled: bool = true) -> WaterProfileScript:
	var p := WaterProfileScript.new()
	p.level_y = 0.0
	p.waves_enabled = enabled
	p.wave_height = 0.35
	p.wave_length = 12.0
	p.wave_speed = 1.2
	p.wave_direction = Vector2(1.0, 0.0)
	return p

func _volume() -> WaterVolumeScript:
	var v = WaterVolumeScript.new()
	v.name = "WavesVolume"
	v.profile = _profile()
	root.add_child(v)
	v.configure_box(Vector3.ZERO, Vector3(120.0, 40.0, 120.0))
	return v

# ─── 1. Regresión F1 ──────────────────────────────────────────────────────

func _test_defaults() -> void:
	var p := WaterProfileScript.new()
	_check("Perfil nuevo: waves_enabled = false", not p.waves_enabled)
	var off: float = WaterWavesScript.offset_at(Vector3(3.0, 0.0, 0.0), p, 1.0)
	_check("Sin olas: offset == 0", is_zero_approx(off))
	var n: Vector3 = WaterWavesScript.normal_at(Vector3(3.0, 0.0, 0.0), p, 1.0)
	_check("Sin olas: normal == UP", n.is_equal_approx(Vector3.UP))

# ─── 2..3. Fórmula ────────────────────────────────────────────────────────

func _test_formula() -> void:
	var p := _profile()
	# En x = L/4 la primaria está en su cresta; la secundaria vale sin(1.7).
	var expected: float = p.wave_height * (0.72 + 0.28 * sin(1.7))
	var crest: float = WaterWavesScript.offset_at(Vector3(3.0, 0.0, 0.0), p, 0.0)
	_check("Cresta esperada ≈ %.4f (obtenido %.4f)" % [expected, crest], absf(crest - expected) < 0.001)
	_check("Amplitud acotada por wave_height", absf(crest) <= p.wave_height + EPS)

	# Recorriendo X, la altura varía (hay onda, no un plano).
	var min_h: float = INF
	var max_h: float = -INF
	for i in 240:
		var x: float = float(i) * 0.5
		var h: float = WaterWavesScript.offset_at(Vector3(x, 0.0, 0.0), p, 0.0)
		min_h = minf(min_h, h)
		max_h = maxf(max_h, h)
	_check("La superficie ondula (rango %.3f m)" % (max_h - min_h), max_h - min_h > 0.4)
	_check("Amplitud dentro de [-A, A]", min_h >= -p.wave_height - EPS and max_h <= p.wave_height + EPS)

func _test_time_phase() -> void:
	var p := _profile()
	var at0: float = WaterWavesScript.offset_at(Vector3(3.0, 0.0, 0.0), p, 0.0)
	var at1: float = WaterWavesScript.offset_at(Vector3(3.0, 0.0, 0.0), p, 1.0)
	_check("El tiempo desplaza la fase (%.3f → %.3f)" % [at0, at1], absf(at1 - at0) > 0.01)

# ─── 4. Normal ────────────────────────────────────────────────────────────

func _test_normal() -> void:
	var p := _profile()
	var n: Vector3 = WaterWavesScript.normal_at(Vector3(0.0, 0.0, 0.0), p, 0.0)
	_check("Normal normalizada (%.4f)" % n.length(), absf(n.length() - 1.0) < EPS)
	_check("Normal mira hacia arriba (y=%.3f)" % n.y, n.y > 0.9)
	_check("Normal inclinada en X (x=%.3f)" % n.x, absf(n.x) > 0.05)

# ─── 5. Consulta y fracción sumergida ─────────────────────────────────────

func _test_query_and_depth() -> void:
	var v := _volume()
	var expected: float = WaterWavesScript.offset_at(Vector3(3.0, 0.0, 0.0), v.profile, v.wave_time)
	_check("surface_height_at incluye la ola (%.4f)" % v.surface_height_at(Vector3(3.0, 0.0, 0.0)),
		absf(v.surface_height_at(Vector3(3.0, 0.0, 0.0)) - expected) < EPS)

	var q = v.query_at(Vector3(3.0, 0.0, 0.0))
	_check("query_at: valid", q.valid)
	_check("query_at: surface_y = level_y + ola", absf(q.surface_y - expected) < EPS)
	_check("query_at: depth = ola (%.4f)" % q.depth, absf(q.depth - expected) < EPS)
	_check("query_at: normal == WaterWaves", q.surface_normal.is_equal_approx(
		WaterWavesScript.normal_at(Vector3(3.0, 0.0, 0.0), v.profile, v.wave_time)))

	# AABB de 2 m de alto centrado en x=3: la fracción usa la superficie ondulada.
	var box := AABB(Vector3(3.0, -1.0, -1.0), Vector3(0.0, 2.0, 2.0))
	var frac: float = v.submerged_fraction(box)
	var expected_frac: float = clampf((expected - (-1.0)) / 2.0, 0.0, 1.0)
	_check("submerged_fraction sigue la ola (%.4f vs %.4f)" % [frac, expected_frac], absf(frac - expected_frac) < 0.01)

	# Regresión: apagar olas devuelve el plano exacto de F1.
	v.profile.waves_enabled = false
	var flat = v.query_at(Vector3(3.0, 0.0, 0.0))
	_check("Olas OFF: surface_y = level_y", absf(flat.surface_y - v.profile.level_y) < EPS)
	_check("Olas OFF: depth = 0 en la lámina", absf(flat.depth) < EPS)
	_check("Olas OFF: normal UP", flat.surface_normal.is_equal_approx(Vector3.UP))
	v.queue_free()

# ─── 6. Sincronía visual ──────────────────────────────────────────────────

func _test_visual_sync() -> void:
	var v := _volume()
	await process_frame
	await process_frame

	var mi: MeshInstance3D = v.get_node_or_null("WaterSurfaceMesh")
	_check("Superficie: nodo WaterSurfaceMesh", mi != null)
	if mi == null:
		v.queue_free()
		return
	_check("Superficie: material ShaderMaterial", mi.material_override is ShaderMaterial)
	var plane := mi.mesh as PlaneMesh
	_check("Superficie: plane subdividido para el oleaje (%s)" % (str(plane.subdivide_width) if plane != null else "sin plane"),
		plane != null and plane.subdivide_width >= 2 and plane.subdivide_depth >= 2)

	# El uniform `wave_time` debe seguir al mismo reloj que la física.
	var mat := mi.material_override as ShaderMaterial
	var before: float = v.wave_time
	v._process(0.25)
	var after: float = v.wave_time
	_check("Reloj del oleaje avanza (%.3f → %.3f)" % [before, after], after > before)
	_check("Shader recibe el mismo wave_time (%.3f)" % float(mat.get_shader_parameter("wave_time")),
		absf(float(mat.get_shader_parameter("wave_time")) - after) < EPS)

	# Paredes separadas y visibles en modo AREA.
	var walls: MeshInstance3D = v.get_node_or_null("WaterWallsMesh")
	_check("Paredes: nodo separado visible", walls != null and walls.visible and walls.mesh != null)

	# Apagar olas vuelve a material plano.
	v.profile.waves_enabled = false
	v._process(0.016)
	await process_frame
	_check("Olas OFF: material vuelve a StandardMaterial3D", mi.material_override is StandardMaterial3D)
	v.queue_free()
	await process_frame

# ─── 7. Serialización ────────────────────────────────────────────────────

func _test_roundtrip() -> void:
	var p := _profile()
	p.wave_direction = Vector2(0.0, -1.0)
	var d: Dictionary = p.to_dict()
	_check("to_dict incluye wave_direction", d.has("wave_direction"))
	var restored := WaterProfileScript.new()
	restored.apply_dict(d)
	_check("Roundtrip: wave_direction preservado", restored.wave_direction.is_equal_approx(Vector2(0.0, -1.0)))
	_check("Roundtrip: waves_enabled preservado", restored.waves_enabled)
	_check("Roundtrip: wave_height preservado", is_equal_approx(restored.wave_height, p.wave_height))

	var legacy := WaterProfileScript.new()
	legacy.apply_dict({})
	_check("JSON antiguo sin wave_direction usa +X", legacy.wave_direction.is_equal_approx(Vector2(1.0, 0.0)))

# ─── Runner ────────────────────────────────────────────────────────────────

func _check(label: String, ok: bool) -> void:
	if ok:
		print("  [OK] %s" % label)
	else:
		print("  [FAIL] %s" % label)
		_failures += 1

func _finish() -> void:
	if _failures == 0:
		print("\n[PASS] Water F3 waves OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)