## test_water_f2_drag.gd — Agua F2: arrastre parametrizado y corriente.
##
## Verifica `water_forces.gd` sin montar física real (la fórmula es pura):
##   1. Sin corriente ni velocidad: fuerza cero.
##   2. En reposo con corriente: acelera HACIA la corriente (deriva).
##   3. Avanzando sin corriente: frena en contra del morro.
##   4. Resistencia lateral > longitudinal (los botes giran limpio).
##   5. Término cuadrático: duplicar velocidad cuadruplica la fuerza.
##   6. La Y de la corriente se ignora (agua horizontal).
##   7. Inmersión 0 → fuerza cero; inmersión escala lineal.
##   8. Simulación 60 Hz: un bote sin motor converge a la corriente.
##   9. Simulación 60 Hz: entrada a 30 m/s frena de forma monótona y no invierte.
##  10. Serialización de los nuevos multiplicadores.
##  11. Presets del editor (WaterTool.cycle_current / cycle_drag).

extends SceneTree

const WaterForcesScript = preload("res://water/water_forces.gd")
const WaterProfileScript = preload("res://water/water_profile.gd")
const WaterVolumeScript = preload("res://water/water_volume.gd")
const WaterToolScript = preload("res://map_editor/water_tool.gd")

const EPS := 0.001
const DT := 1.0 / 60.0

var _failures: int = 0

func _init() -> void:
	print("=== Water F2 (drag & current) Test ===")
	_test_zero_state()
	_test_drift_toward_current()
	_test_longitudinal_deceleration()
	_test_lateral_vs_longitudinal()
	_test_quadratic_scaling()
	_test_current_y_ignored()
	_test_submersion_gate()
	_test_drift_simulation()
	_test_30ms_entry()
	_test_profile_roundtrip()
	_test_editor_presets()
	_finish()

# ─── Helpers ───────────────────────────────────────────────────────────────

func _profile(lin: float, quad: float, lat: float = 2.2, vert: float = 1.0) -> WaterProfileScript:
	var p := WaterProfileScript.new()
	p.drag_linear = lin
	p.drag_quadratic = quad
	p.drag_lateral_multiplier = lat
	p.drag_vertical_multiplier = vert
	return p

## Forward del chasis alineado con -Z del mundo (Basis identidad).
func _force(velocity: Vector3, current: Vector3, submerged: float, profile) -> Vector3:
	return WaterForcesScript.compute_acceleration(velocity, Basis.IDENTITY, current, submerged, profile)

## Integra un paso de la ecuación de movimiento usando sólo arrastre.
func _integrate(velocity: Vector3, current: Vector3, profile) -> Vector3:
	var accel: Vector3 = _force(velocity, current, 1.0, profile)
	return velocity + accel * DT

# ─── 1..7: contrato de la fórmula ─────────────────────────────────────────

func _test_zero_state() -> void:
	var f := _force(Vector3.ZERO, Vector3.ZERO, 1.0, _profile(1.6, 0.05))
	_check("Sin velocidad ni corriente: fuerza == 0", f.length() < EPS)

func _test_drift_toward_current() -> void:
	# Corriente +X = eje LATERAL del chasis (morro -Z): se usa lat = 1.0 para
	# medir la magnitud isótropa sin mezclar el multiplicador lateral.
	var prop := _profile(2.0, 0.0, 1.0)
	var f := _force(Vector3.ZERO, Vector3(3.0, 0.0, 0.0), 1.0, prop)
	_check("En reposo con corriente +X: aceleración hacia +X (%.2f)" % f.x, f.x > 0.0)
	# a = -k*(0 - u) = k*u -> 2*3 = 6 m/s²
	_check("Magnitud esperada k*u = 6 m/s² (%.3f)" % f.length(), absf(f.length() - 6.0) < EPS)

func _test_longitudinal_deceleration() -> void:
	var prop := _profile(1.6, 0.0)
	# Avanzando a 10 m/s hacia -Z (morro del chasis con Basis identidad).
	var v := Vector3(0.0, 0.0, -10.0)
	var f := _force(v, Vector3.ZERO, 1.0, prop)
	_check("Avanza sin corriente: fuerza opuesta al morro (%.2f)" % f.z, f.z > 0.0)
	_check("Magnitud lineal k*v = 16 m/s² (%.3f)" % f.length(), absf(f.length() - 16.0) < EPS)

func _test_lateral_vs_longitudinal() -> void:
	# Sólo término lineal para comparar multiplicadores con exactitud.
	var prop := _profile(2.0, 0.0, 2.5, 1.0)
	var f_fwd := _force(Vector3(0.0, 0.0, -5.0), Vector3.ZERO, 1.0, prop).length()
	var f_lat := _force(Vector3(5.0, 0.0, 0.0), Vector3.ZERO, 1.0, prop).length()
	_check("Lateral (%.2f) > longitudinal (%.2f)" % [f_lat, f_fwd], f_lat > f_fwd)
	_check("Lateral = long × 2.5 (%.3f vs %.3f)" % [f_lat, f_fwd * 2.5], absf(f_lat - f_fwd * 2.5) < EPS)

func _test_quadratic_scaling() -> void:
	var prop := _profile(0.0, 0.5)
	var f1 := _force(Vector3(0.0, 0.0, -4.0), Vector3.ZERO, 1.0, prop).length()
	var f2 := _force(Vector3(0.0, 0.0, -8.0), Vector3.ZERO, 1.0, prop).length()
	_check("Cuadrático: 2× velocidad → ~4× fuerza (%.2f / %.2f)" % [f2, f1], absf(f2 / f1 - 4.0) < 0.01)

func _test_current_y_ignored() -> void:
	# lat = 1.0: la corriente +X es lateral para un chasis mirando a -Z.
	var prop := _profile(1.6, 0.0, 1.0)
	# Corriente con Y: no debe generar fuerza vertical ni cambiar el plano XZ.
	var f := _force(Vector3.ZERO, Vector3(2.0, 9.0, 0.0), 1.0, prop)
	_check("Corriente con Y: sin fuerza vertical (%.4f)" % f.y, absf(f.y) < EPS)
	_check("Corriente con Y: fuerza X = k*2 (%.3f)" % f.x, absf(f.x - 3.2) < EPS)

func _test_submersion_gate() -> void:
	var prop := _profile(1.6, 0.05)
	var dry := _force(Vector3(0.0, 0.0, -10.0), Vector3.ZERO, 0.0, prop)
	_check("Inmersión 0: fuerza cero", dry.length() < EPS)
	var full := _force(Vector3(0.0, 0.0, -10.0), Vector3.ZERO, 1.0, prop)
	var half := _force(Vector3(0.0, 0.0, -10.0), Vector3.ZERO, 0.5, prop)
	_check("Inmersión 0.5: mitad de fuerza (%.3f / %.3f)" % [half.length(), full.length()], absf(half.length() - full.length() * 0.5) < EPS)
	_check("submersion_fraction(0.5 m) = 0.5", absf(WaterForcesScript.submersion_fraction(0.5) - 0.5) < EPS)
	_check("submersion_fraction(-1) = 0", is_zero_approx(WaterForcesScript.submersion_fraction(-1.0)))

# ─── 8..9: simulaciones a 60 Hz ────────────────────────────────────────────

## Bote sin motor soltado en una corriente de 2 m/s: debe converger a la
## corriente (drag relativo), no quedarse quieto ni acelerar sin límite.
func _test_drift_simulation() -> void:
	var prop := _profile(1.6, 0.05)
	var current := Vector3(2.0, 0.0, 0.0)
	var v := Vector3.ZERO
	for i in 600:  # 10 s
		v = _integrate(v, current, prop)
	_check("Deriva: velocidad final ≈ corriente (%.3f m/s)" % v.x, absf(v.x - 2.0) < 0.05)
	_check("Deriva: sin componente Z (%.4f)" % v.z, absf(v.z) < 0.01)

## Entrada a 30 m/s con el perfil por defecto: frena de forma monótona, rápido
## pero sin invertir el sentido ni explotar numéricamente.
func _test_30ms_entry() -> void:
	var prop := _profile(1.6, 0.05)
	var v := Vector3(0.0, 0.0, -30.0)
	var prev_speed: float = v.length()
	var monotonic := true
	var max_accel: float = 0.0
	for i in 300:  # 5 s
		var accel: Vector3 = _force(v, Vector3.ZERO, 1.0, prop)
		max_accel = maxf(max_accel, accel.length())
		v = v + accel * DT
		var spd: float = v.length()
		if spd > prev_speed + 0.01:
			monotonic = false
		prev_speed = spd
	_check("Entrada 30 m/s: frenada monótona", monotonic)
	_check("Entrada 30 m/s: tras 5 s velocidad < 0.5 (%.3f)" % v.length(), v.length() < 0.5)
	_check("Entrada 30 m/s: no invierte el sentido (z <= 0, %.4f)" % v.z, v.z <= 0.0001)
	_check("Entrada 30 m/s: aceleración acotada (< 150 m/s², %.1f)" % max_accel, max_accel < 150.0)

# ─── 10..11: persistencia y editor ────────────────────────────────────────

func _test_profile_roundtrip() -> void:
	var p := _profile(2.75, 0.12, 3.1, 0.6)
	p.current_velocity = Vector3(1.5, 0.0, -0.25)
	var restored := WaterProfileScript.new()
	restored.apply_dict(p.to_dict())
	_check("Roundtrip: drag_lateral_multiplier (%.2f)" % restored.drag_lateral_multiplier, is_equal_approx(restored.drag_lateral_multiplier, 3.1))
	_check("Roundtrip: drag_vertical_multiplier (%.2f)" % restored.drag_vertical_multiplier, is_equal_approx(restored.drag_vertical_multiplier, 0.6))
	_check("Roundtrip: current_velocity", restored.current_velocity.is_equal_approx(Vector3(1.5, 0.0, -0.25)))

func _test_editor_presets() -> void:
	var vol = WaterVolumeScript.new()
	vol.profile = _profile(1.6, 0.05)
	var tool = WaterToolScript.new()

	var c0: Vector3 = tool.cycle_current(vol)
	_check("Preset corriente 1: +X 2 m/s (%.2f,%.2f,%.2f)" % [c0.x, c0.y, c0.z], c0.is_equal_approx(Vector3(2.0, 0.0, 0.0)))
	var c1: Vector3 = tool.cycle_current(vol)
	_check("Preset corriente 2: +Z 2 m/s", c1.is_equal_approx(Vector3(0.0, 0.0, 2.0)))
	# Tras 6 ciclos vuelve a cero.
	for i in 4:
		tool.cycle_current(vol)
	_check("Preset corriente: ciclo completo vuelve a 0", vol.profile.current_velocity.is_equal_approx(Vector3.ZERO))

	var d0: Vector2 = tool.cycle_drag(vol)
	_check("Preset arrastre 1: ligero (%.2f, %.3f)" % [d0.x, d0.y], d0.is_equal_approx(Vector2(0.8, 0.015)))
	tool.cycle_drag(vol)
	tool.cycle_drag(vol)
	_check("Preset arrastre 3: sin fricción (0,0)", is_zero_approx(vol.profile.drag_linear) and is_zero_approx(vol.profile.drag_quadratic))

	vol.free()

# ─── Runner ────────────────────────────────────────────────────────────────

func _check(label: String, ok: bool) -> void:
	if ok:
		print("  [OK] %s" % label)
	else:
		print("  [FAIL] %s" % label)
		_failures += 1

func _finish() -> void:
	if _failures == 0:
		print("\n[PASS] Water F2 drag & current OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)