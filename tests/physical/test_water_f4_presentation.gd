## test_water_f4_presentation.gd — Agua F4: splash, estela y hélices.
##
## Verifica la capa de presentación sin depender de una escena completa:
##   1. Contrato del cruce `<=0 → >0` (`should_splash`).
##   2. Intensidad del splash acotada y monótona.
##   3. Audio procedural: WAV 16 bits, 22050 Hz, ~0.45 s, con señal y cacheado.
##   4. `WaterSplashFx.spawn`: partículas one_shot emitiendo + audio asignado.
##   5. `WaterWakeFx`: nace apagada, enciende/apaga y orienta la espuma.
##   6. Mallas 401/402 exponen un nodo `Rotor` con 3 aspas.
##   7. Providers 401/402 giran el rotor proporcionalmente al throttle.

extends SceneTree

const ForceBlocksMeshes = preload("res://core/meshes/force_blocks_meshes.gd")
const WaterSplashFxScript = preload("res://water/water_splash_fx.gd")
const WaterWakeFxScript = preload("res://water/water_wake_fx.gd")
const WaterTurbineProvider = preload("res://driving/blocks/propulsion/water_turbine_provider.gd")
const OutboardMotorProvider = preload("res://driving/blocks/propulsion/outboard_motor_provider.gd")

const EPS := 0.001
const CELL := 0.5

var _failures: int = 0
var _root: Node3D = null

func _init() -> void:
	print("=== Water F4 (presentation) Test ===")
	_root = Node3D.new()
	_root.name = "FxRoot"
	root.add_child(_root)
	await process_frame

	_test_splash_contract()
	_test_splash_strength()
	_test_procedural_audio()
	await _test_splash_spawn()
	_test_wake_fx()
	_test_rotor_meshes()
	await _test_providers_spin_rotor()
	_finish()

# ─── 1..3: contratos puros ────────────────────────────────────────────────

func _test_splash_contract() -> void:
	_check("Cruce seco→mojado dispara splash", WaterSplashFxScript.should_splash(false, true))
	_check("Seguir sumergido NO dispara splash", not WaterSplashFxScript.should_splash(true, true))
	_check("Salir del agua NO dispara splash", not WaterSplashFxScript.should_splash(true, false))
	_check("Sin agua NO dispara splash", not WaterSplashFxScript.should_splash(false, false))

func _test_splash_strength() -> void:
	var lo: float = WaterSplashFxScript.strength_for(0.0, 0.0)
	var mid: float = WaterSplashFxScript.strength_for(5.0, 10.0)
	var hi: float = WaterSplashFxScript.strength_for(80.0, 200.0)
	_check("Intensidad mínima acotada (%.2f)" % lo, is_equal_approx(lo, WaterSplashFxScript.MIN_STRENGTH))
	_check("Intensidad máxima acotada (%.2f)" % hi, is_equal_approx(hi, WaterSplashFxScript.MAX_STRENGTH))
	_check("Intensidad monótona (%.2f < %.2f)" % [lo, mid], mid > lo and mid < hi)

func _test_procedural_audio() -> void:
	var wav: AudioStreamWAV = WaterSplashFxScript.build_splash_stream()
	_check("Audio: stream no nulo", wav != null)
	if wav == null:
		return
	_check("Audio: 16 bits", wav.format == AudioStreamWAV.FORMAT_16_BITS)
	_check("Audio: 22050 Hz (%d)" % wav.mix_rate, wav.mix_rate == 22050)
	_check("Audio: mono", not wav.stereo)
	var expected_bytes: int = int(22050 * 0.45) * 2
	_check("Audio: ~0.45 s de PCM (%d bytes)" % wav.data.size(),
		absi(wav.data.size() - expected_bytes) <= 4)
	var nonzero: int = 0
	for i in range(0, wav.data.size(), 2):
		if wav.data[i] != 0 or wav.data[i + 1] != 0:
			nonzero += 1
	_check("Audio: contiene señal (%d muestras)" % nonzero, nonzero > 100)
	_check("Audio: cacheado (misma instancia)", WaterSplashFxScript.build_splash_stream() == wav)

# ─── 4..5: nodos de efecto ────────────────────────────────────────────────

func _test_splash_spawn() -> void:
	var pos := Vector3(3.0, 1.5, -2.0)
	var fx = WaterSplashFxScript.spawn(_root, pos, 1.0)
	_check("Splash: nodo creado", fx != null)
	if fx == null:
		return
	await process_frame
	_check("Splash: posición en el punto de contacto (%.2f,%.2f,%.2f)" % [fx.global_position.x, fx.global_position.y, fx.global_position.z],
		fx.global_position.is_equal_approx(pos))
	var particles: CPUParticles3D = fx.get_node_or_null("SplashParticles")
	_check("Splash: contiene CPUParticles3D", particles != null)
	if particles != null:
		_check("Splash: one_shot", particles.one_shot)
		_check("Splash: emitiendo", particles.emitting)
		_check("Splash: partículas en el mundo (local_coords=false)", not particles.local_coords)
	_check("Splash: ráfaga emitida en el punto de contacto (%.2f,%.2f,%.2f)" % [fx.emitted_at.x, fx.emitted_at.y, fx.emitted_at.z],
		fx.emitted_at.is_equal_approx(pos))
	var audio: AudioStreamPlayer3D = fx.get_node_or_null("SplashAudio")
	_check("Splash: contiene AudioStreamPlayer3D", audio != null)
	if audio != null:
		_check("Splash: audio procedural asignado", audio.stream != null and audio.stream is AudioStreamWAV)
	fx.queue_free()
	await process_frame

	# Regresión del bug "splash en sitios aleatorios": con un padre rotado y
	# desplazado, la ráfaga debe emitirse en la posición de MUNDO pedida.
	var holder := Node3D.new()
	holder.position = Vector3(50.0, 0.0, -30.0)
	holder.rotation_degrees.y = 37.0
	_root.add_child(holder)
	var pos2 := Vector3(3.0, 1.5, -2.0)
	var fx2 = WaterSplashFxScript.spawn(holder, pos2, 0.5)
	_check("Splash con padre transformado: posición global correcta", fx2 != null and fx2.global_position.is_equal_approx(pos2))
	_check("Splash con padre transformado: emitido tras posicionar", fx2 != null and fx2.emitted_at.is_equal_approx(pos2))
	if fx2 != null:
		fx2.queue_free()
	holder.queue_free()
	await process_frame

func _test_wake_fx() -> void:
	var fx = WaterWakeFxScript.create(_root, Vector3.ZERO)
	_check("Estela: nodo creado", fx != null)
	if fx == null:
		return
	_check("Estela: nace apagada", not fx.particles.emitting)
	fx.update_at(Vector3(1.0, 0.0, 1.0), Vector3.BACK, 0.8)
	fx.set_active(true)
	_check("Estela: activa emite", fx.particles.emitting)
	_check("Estela: orientación hacia atrás", fx.particles.direction.is_equal_approx(Vector3.BACK))
	_check("Estela: intensidad reportada", fx.is_active())
	fx.set_active(false)
	_check("Estela: desactivada deja de emitir", not fx.particles.emitting)
	fx.queue_free()

# ─── 6..7: hélices ────────────────────────────────────────────────────────

func _test_rotor_meshes() -> void:
	for t in [401, 402]:
		var node: Node3D = ForceBlocksMeshes.create_visual(t, CELL)
		_check("Malla %d creada" % t, node != null)
		if node == null:
			continue
		var rotor: Node3D = node.get_node_or_null("Rotor")
		_check("Malla %d expone Rotor" % t, rotor != null)
		if rotor != null:
			var blades: int = 0
			for child in rotor.get_children():
				if child is MeshInstance3D:
					blades += 1
			# Hub + 3 aspas.
			_check("Malla %d: rotor con hub + 3 aspas (%d)" % [t, blades], blades >= 4)
		node.free()

func _test_providers_spin_rotor() -> void:
	var turbine_script = WaterTurbineProvider
	var outboard_script = OutboardMotorProvider
	await _check_provider_spin(turbine_script, 401, "Turbina 401")
	await _check_provider_spin(outboard_script, 402, "Fuera de borda 402")

func _check_provider_spin(prov_script, part_type: int, label: String) -> void:
	var body := RigidBody3D.new()
	body.mass = 100.0
	body.gravity_scale = 0.0
	body.can_sleep = false
	_root.add_child(body)
	await physics_frame
	await physics_frame

	var visual: Node3D = ForceBlocksMeshes.create_visual(part_type, CELL)
	_root.add_child(visual)

	var prov = prov_script.new()
	prov.part_type = part_type
	prov.chassis = body
	prov.local_pos = Vector3.ZERO
	prov.local_basis = Basis.IDENTITY
	prov.visual_node = visual
	prov.setup({})

	var rotor: Node3D = visual.get_node_or_null("Rotor")
	var before: float = rotor.rotation.z if rotor != null else 0.0
	for i in 10:
		prov.apply(1.0 / 60.0, {"throttle": 0.6, "steer": 0.0})
	var after: float = rotor.rotation.z if rotor != null else 0.0
	_check("%s: el rotor gira con throttle (%.3f → %.3f)" % [label, before, after], absf(after - before) > 0.01)

	# Sin throttle el rotor no avanza.
	var hold: float = rotor.rotation.z if rotor != null else 0.0
	for i in 10:
		prov.apply(1.0 / 60.0, {"throttle": 0.0, "steer": 0.0})
	var hold_after: float = rotor.rotation.z if rotor != null else 0.0
	_check("%s: sin throttle el rotor se detiene" % label, absf(hold_after - hold) < EPS)

	visual.queue_free()
	body.queue_free()
	await process_frame

# ─── Runner ────────────────────────────────────────────────────────────────

func _check(label: String, ok: bool) -> void:
	if ok:
		print("  [OK] %s" % label)
	else:
		print("  [FAIL] %s" % label)
		_failures += 1

func _finish() -> void:
	if _failures == 0:
		print("\n[PASS] Water F4 presentation OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)