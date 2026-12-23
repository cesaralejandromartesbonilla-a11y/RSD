## test_arcade_a4_game_feel.gd — Bloque D (Arcade A4).
##
## Verifica:
##   1. Persistencia de ajustes de game feel con clamp y defaults.
##   2. Audio de derrape: stream PCM en bucle + pitch/volumen por superficie.
##   3. Marcas de neumático: pool MultiMesh, espaciado y color por superficie.
##   4. Bonus suave de engranajes (punta vs par) sin perder el pool de motores.
##   5. Sensibilidad de dirección aplicada por el backend.
##   6. Coherencia aero: 390 sólo aporta fuerza en su provider; 388/389 pares.

extends SceneTree

const UserPreferences = preload("res://core/user_preferences.gd")
const ArcadeSkidAudio = preload("res://driving/backends/arcade_skid_audio.gd")
const ArcadeSkidMarks = preload("res://driving/backends/arcade_skid_marks.gd")
const ArcadeDriveBackend = preload("res://driving/backends/arcade_drive_backend.gd")
const SpawnerArcadeBuilder = preload("res://driving/spawner/spawner_arcade_builder.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartEnums = preload("res://core/part_enums.gd")
const AerodynamicsValidator = preload("res://core/validators/aerodynamics_validator.gd")
const SpoilerProvider = preload("res://driving/blocks/aero/spoiler_provider.gd")
const AileronProvider = preload("res://driving/blocks/aero/aileron_provider.gd")
const WingFinProvider = preload("res://driving/blocks/aero/wing_fin_provider.gd")

const EPS := 0.001
const TMP_SETTINGS := "user://test_a4_settings.cfg"

var _failures: int = 0
var _root: Node3D = null

func _init() -> void:
	print("=== Arcade A4 (game feel) Test ===")
	_root = Node3D.new()
	_root.name = "A4Root"
	root.add_child(_root)
	await process_frame

	_test_game_feel_prefs()
	_test_skid_audio_stream()
	await _test_skid_audio_state()
	await _test_skid_marks()
	_test_gear_bonus()
	_test_steer_sensitivity()
	await _test_aero_coherence()
	_test_cleanup()
	_finish()

# ─── 1. Preferencias ──────────────────────────────────────────────────────

func _test_game_feel_prefs() -> void:
	_remove_tmp()
	var defaults: Dictionary = UserPreferences.load_game_feel(TMP_SETTINGS)
	_check("Prefs: defaults sin archivo (1.0/1.0/1.0)",
		is_equal_approx(defaults["steer_sensitivity"], 1.0)
		and is_equal_approx(defaults["air_control"], 1.0)
		and is_equal_approx(defaults["suspension_stiffness"], 1.0))

	var saved: Dictionary = UserPreferences.save_game_feel({
		"steer_sensitivity": 9.0,
		"air_control": -3.0,
		"suspension_stiffness": 0.1,
	}, TMP_SETTINGS)
	_check("Prefs: clamp al guardar (1.5 / 0.0 / 0.6)",
		is_equal_approx(saved["steer_sensitivity"], 1.5)
		and is_zero_approx(saved["air_control"])
		and is_equal_approx(saved["suspension_stiffness"], 0.6))

	var loaded: Dictionary = UserPreferences.load_game_feel(TMP_SETTINGS)
	_check("Prefs: roundtrip persistido",
		is_equal_approx(loaded["steer_sensitivity"], 1.5)
		and is_zero_approx(loaded["air_control"])
		and is_equal_approx(loaded["suspension_stiffness"], 0.6))
	_remove_tmp()

func _remove_tmp() -> void:
	if FileAccess.file_exists(TMP_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_SETTINGS))

# ─── 2. Audio de derrape ──────────────────────────────────────────────────

func _test_skid_audio_stream() -> void:
	var wav: AudioStreamWAV = ArcadeSkidAudio.build_skid_stream()
	_check("Audio: stream no nulo", wav != null)
	if wav == null:
		return
	_check("Audio: 16 bits / 22050 Hz", wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate == 22050)
	_check("Audio: bucle forward", wav.loop_mode == AudioStreamWAV.LOOP_FORWARD)
	_check("Audio: loop_end = muestras (%d)" % wav.loop_end, wav.loop_end == wav.data.size() / 2)
	var nonzero: int = 0
	for i in range(0, wav.data.size(), 2):
		if wav.data[i] != 0 or wav.data[i + 1] != 0:
			nonzero += 1
	_check("Audio: contiene señal (%d muestras)" % nonzero, nonzero > 200)
	_check("Audio: cacheado", ArcadeSkidAudio.build_skid_stream() == wav)

func _test_skid_audio_state() -> void:
	var body := Node3D.new()
	body.name = "AudioBody"
	_root.add_child(body)
	var skid := ArcadeSkidAudio.new()
	skid.attach(body)
	_check("Audio: player colgado del chasis", skid.player != null and skid.player.get_parent() == body)
	_check("Audio: arranca en silencio", skid.player.volume_db <= -79.0)

	for i in 40:
		skid.update(1.0 / 60.0, true, "asphalt", 1.0)
	var asphalt_db: float = skid.player.volume_db
	var asphalt_pitch: float = skid.player.pitch_scale
	_check("Audio: asfalto audible (%.1f dB)" % asphalt_db, asphalt_db > -30.0 and skid.is_audible())
	_check("Audio: pitch de asfalto (%.2f)" % asphalt_pitch, is_equal_approx(asphalt_pitch, 1.25))

	for i in 40:
		skid.update(1.0 / 60.0, true, "mud", 1.0)
	_check("Audio: barro más grave (pitch %.2f)" % skid.player.pitch_scale, skid.player.pitch_scale < asphalt_pitch)
	_check("Audio: barro más fuerte (%.1f dB)" % skid.player.volume_db, skid.player.volume_db > asphalt_db)

	for i in 90:
		skid.update(1.0 / 60.0, false, "mud", 0.0)
	_check("Audio: al dejar de derrapar vuelve a silencio (%.1f dB)" % skid.player.volume_db,
		skid.player.volume_db <= -79.0 and not skid.is_audible())
	body.queue_free()
	await process_frame

# ─── 3. Marcas de neumático ───────────────────────────────────────────────

func _test_skid_marks() -> void:
	var holder := Node3D.new()
	holder.name = "MarksHolder"
	_root.add_child(holder)
	await process_frame
	var marks = ArcadeSkidMarks.create(holder)
	_check("Marcas: MultiMesh creado", marks != null and marks.multimesh_instance != null)
	if marks == null:
		holder.queue_free()
		return

	_check("Marcas: primera marca aceptada",
		marks.drop(0, Vector3.ZERO, Vector3.UP, Vector3.BACK, "asphalt"))

	# Nota: los getters de MultiMesh devuelven defaults en headless; el propio
	# sistema expone `last_transform`/`last_color` para poder verificar.
	var xf: Transform3D = marks.last_transform
	_check("Marcas: en el suelo (+offset normal, y=%.3f)" % xf.origin.y,
		absf(xf.origin.y - ArcadeSkidMarks.SURFACE_OFFSET) < EPS and absf(xf.origin.x) < EPS)
	_check("Marcas: color de asfalto", marks.last_color.is_equal_approx(ArcadeSkidMarks.SURFACE_COLORS["asphalt"]))

	_check("Marcas: espaciado mínimo respetado",
		not marks.drop(0, Vector3(0.0, 0.0, 0.1), Vector3.UP, Vector3.BACK, "asphalt"))
	_check("Marcas: marca separada aceptada",
		marks.drop(0, Vector3(0.0, 0.0, 0.5), Vector3.UP, Vector3.BACK, "asphalt"))
	_check("Marcas: 2 visibles (%d)" % marks.get_visible_count(), marks.get_visible_count() == 2)

	marks.drop(1, Vector3(0.0, 0.0, 1.2), Vector3.UP, Vector3.BACK, "mud")
	_check("Marcas: color por superficie (barro)", marks.last_color.is_equal_approx(ArcadeSkidMarks.SURFACE_COLORS["mud"]))

	# Desbordar el pool: el anillo nunca supera MAX_MARKS visibles.
	for i in ArcadeSkidMarks.MAX_MARKS + 20:
		marks.drop(2, Vector3(float(i) * 0.5, 0.0, 5.0), Vector3.UP, Vector3.BACK, "dirt")
	_check("Marcas: pool acotado (%d)" % marks.get_visible_count(),
		marks.get_visible_count() == ArcadeSkidMarks.MAX_MARKS)

	marks.clear()
	_check("Marcas: clear() vacía el pool", marks.get_visible_count() == 0)
	holder.queue_free()
	await process_frame

# ─── 4. Bonus de engranajes ───────────────────────────────────────────────

func _test_gear_bonus() -> void:
	# Ratio 2.0 (overdrive): más punta, algo menos de par.
	var od := PowertrainSolver.PowertrainResult.new()
	od.total_ratio = 2.0
	od.total_torque = 300.0
	od.max_wheel_speed = 35.0
	var b_od: Dictionary = SpawnerArcadeBuilder.apply_power_bonus(od, 100.0)
	_check("Engranajes: overdrive sube punta (%.2f)" % b_od["max_speed"], b_od["max_speed"] > 35.0)
	_check("Engranajes: overdrive baja par (%.1f)" % b_od["torque"], b_od["torque"] < 300.0)
	_check("Engranajes: punta acotada (%.2f)" % b_od["max_speed"], b_od["max_speed"] <= 35.0 * 1.25 + EPS)

	# Ratio 0.8 (reducción): más par, menos punta.
	var red := PowertrainSolver.PowertrainResult.new()
	red.total_ratio = 0.8
	red.total_torque = 300.0
	red.max_wheel_speed = 35.0
	var b_red: Dictionary = SpawnerArcadeBuilder.apply_power_bonus(red, 100.0)
	_check("Engranajes: reducción baja punta (%.2f)" % b_red["max_speed"], b_red["max_speed"] < 35.0)
	_check("Engranajes: reducción sube par (%.1f)" % b_red["torque"], b_red["torque"] > 300.0)

	# El par nunca cae por debajo del pool global de motores.
	var b_floor: Dictionary = SpawnerArcadeBuilder.apply_power_bonus(od, 400.0)
	_check("Engranajes: par nunca < pool (%.1f)" % b_floor["torque"], b_floor["torque"] >= 400.0)

	# Ratio neutro: sin bonus.
	var neutral := PowertrainSolver.PowertrainResult.new()
	neutral.total_ratio = 1.0
	neutral.total_torque = 300.0
	neutral.max_wheel_speed = 35.0
	var b_neutral: Dictionary = SpawnerArcadeBuilder.apply_power_bonus(neutral, 100.0)
	_check("Engranajes: ratio 1.0 neutro",
		is_equal_approx(b_neutral["max_speed"], 35.0) and is_equal_approx(b_neutral["torque"], 300.0))

# ─── 5. Sensibilidad de dirección ─────────────────────────────────────────

func _test_steer_sensitivity() -> void:
	var backend := ArcadeDriveBackend.new()
	backend.max_steer_deg = 30.0
	backend.steer_sensitivity = 1.0
	var full: Dictionary = backend.apply_steering(1.0, [], [], null,
		{ "steer_speed": 1000.0, "return_speed": 1000.0, "steer_scale": 1.0 })
	_check("Dirección: 30° con sensibilidad 1.0 (%.2f)" % full["first_deg"], absf(absf(float(full["first_deg"])) - 30.0) < 0.5)

	backend.steer_sensitivity = 0.5
	var half: Dictionary = backend.apply_steering(1.0, [], [], null,
		{ "steer_speed": 1000.0, "return_speed": 1000.0, "steer_scale": 1.0 })
	_check("Dirección: 15° con sensibilidad 0.5 (%.2f)" % half["first_deg"], absf(absf(float(half["first_deg"])) - 15.0) < 0.5)

# ─── 6. Coherencia aero ───────────────────────────────────────────────────

func _test_aero_coherence() -> void:
	var val := AerodynamicsValidator.new()
	var props_spoiler: Dictionary = val.call("_evaluate_aero_properties",
		PartConfig.make(PartEnums.PartType.PART_SPOILER, Vector3i(0, 3, 3)), 0)
	_check("Aero 390: sin downforce global (provider lo aplica)", is_zero_approx(float(props_spoiler.cl)))
	_check("Aero 390: sin drag global (%.3f)" % float(props_spoiler.cd), absf(float(props_spoiler.cd)) < EPS)

	for t in [PartEnums.PartType.PART_AILERON, PartEnums.PartType.PART_WING_FIN]:
		var p: Dictionary = val.call("_evaluate_aero_properties", PartConfig.make(t, Vector3i(0, 3, 3)), 0)
		_check("Aero %d: placa delgada sin Cl" % t, is_zero_approx(float(p.cl)) and float(p.cd) <= 0.06)

	# El spoiler sí aplica fuerza en su provider (autoridad única).
	var body := RigidBody3D.new()
	body.mass = 200.0
	body.gravity_scale = 0.0
	body.can_sleep = false
	_root.add_child(body)
	await physics_frame
	await physics_frame

	var cfg := PartConfig.make(PartEnums.PartType.PART_SPOILER, Vector3i.ZERO)
	var spoiler = SpoilerProvider.new()
	spoiler.part_type = PartEnums.PartType.PART_SPOILER
	spoiler.config = cfg
	spoiler.chassis = body
	spoiler.local_pos = Vector3.ZERO
	spoiler.local_basis = Basis.IDENTITY
	spoiler.setup({})
	spoiler.apply(1.0 / 60.0, { "speed_abs": 30.0, "velocity": Vector3(0.0, 0.0, -30.0), "up": Vector3.UP })
	var st: Dictionary = spoiler.get_telemetry()
	_check("Aero 390 provider: aplica downforce (%.1f N)" % float(st.get("force_n", 0.0)), float(st.get("force_n", 0.0)) < -1.0)
	_check("Aero 390 provider: aplica drag (%.1f N)" % float(st.get("drag_n", 0.0)), float(st.get("drag_n", 0.0)) > 1.0)

	# Alerón y deriva: sólo par, nunca fuerza.
	var aileron = AileronProvider.new()
	aileron.part_type = PartEnums.PartType.PART_AILERON
	aileron.config = PartConfig.make(PartEnums.PartType.PART_AILERON, Vector3i.ZERO)
	aileron.chassis = body
	aileron.local_pos = Vector3.ZERO
	aileron.local_basis = Basis.IDENTITY
	aileron.setup({})
	aileron.apply(1.0 / 60.0, { "speed_abs": 30.0, "velocity": Vector3(0.0, 0.0, -30.0), "up": Vector3.UP, "steer": 1.0 })
	var at: Dictionary = aileron.get_telemetry()
	_check("Aero 388: par de alabeo (%.1f Nm)" % float(at.get("torque_nm", 0.0)), absf(float(at.get("torque_nm", 0.0))) > 1.0)
	_check("Aero 388: sin fuerza neta", is_zero_approx(float(at.get("force_n", 0.0))))

	var fin = WingFinProvider.new()
	fin.part_type = PartEnums.PartType.PART_WING_FIN
	fin.config = PartConfig.make(PartEnums.PartType.PART_WING_FIN, Vector3i.ZERO)
	fin.chassis = body
	fin.local_pos = Vector3.ZERO
	fin.local_basis = Basis.IDENTITY
	fin.setup({})
	fin.apply(1.0 / 60.0, { "speed_abs": 30.0, "velocity": Vector3(0.0, 0.0, -30.0), "up": Vector3.UP, "steer": 1.0 })
	var ft: Dictionary = fin.get_telemetry()
	_check("Aero 389: par de guiñada (%.1f Nm)" % float(ft.get("torque_nm", 0.0)), absf(float(ft.get("torque_nm", 0.0))) > 1.0)
	_check("Aero 389: sin fuerza neta", is_zero_approx(float(ft.get("force_n", 0.0))))

	body.queue_free()
	await process_frame

# ─── Runner ────────────────────────────────────────────────────────────────

func _test_cleanup() -> void:
	_remove_tmp()

func _check(label: String, ok: bool) -> void:
	if ok:
		print("  [OK] %s" % label)
	else:
		print("  [FAIL] %s" % label)
		_failures += 1

func _finish() -> void:
	if _failures == 0:
		print("\n[PASS] Arcade A4 game feel OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)