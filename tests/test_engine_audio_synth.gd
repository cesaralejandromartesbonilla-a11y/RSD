## test_engine_audio_synth.gd
## Gate M3: Verifica el sintetizador matemático de audio (EngineAudioSynth):
##   1. Genera muestras PCM reales (RMS > 0) sin archivos WAV.
##   2. Diferencia frecuencia/cadencia entre 1 cilindro y 4 cilindros a 800 vs 3200 RPM.
##   3. Verifica efecto del colector de escape (has_muffler) en la energía de alta frecuencia.

extends SceneTree

const EngineAudioSynth = preload("res://audio/engine_audio_synth.gd")

func _init() -> void:
	print("\n=== RSD Gate M3: Sintetizador Matemático de Audio (EngineAudioSynth) ===")

	var synth := EngineAudioSynth.new()
	# 1. Monocilíndrico a ralentí (800 RPM)
	synth.configure([0.0], false, false)
	synth.rpm = 800.0
	synth.throttle = 0.1
	var buf_idle := synth.synthesize_frames(2048)
	var rms_idle: float = _calc_rms(buf_idle)
	var zcr_idle: int = _count_zero_crossings(buf_idle)
	assert(rms_idle > 0.01, "Buffer de ralentí debe tener señal PCM activa (RMS=%.4f)" % rms_idle)

	# 2. Monocilíndrico a altas RPM (3200 RPM, throttle 1.0) -> más cruces por cero y mayor energía
	synth.rpm = 3200.0
	synth.throttle = 1.0
	var buf_high := synth.synthesize_frames(2048)
	var rms_high: float = _calc_rms(buf_high)
	var zcr_high: int = _count_zero_crossings(buf_high)
	assert(zcr_high > zcr_idle, "3200 RPM debe tener mayor frecuencia (ZCR %d > %d)" % [zcr_high, zcr_idle])
	assert(rms_high > rms_idle, "Carga completa debe tener mayor energía RMS (%.4f > %.4f)" % [rms_high, rms_idle])
	print("   ✅ Mono 1-Cil: 800 RPM (RMS=%.3f, ZCR=%d) -> 3200 RPM (RMS=%.3f, ZCR=%d)" % [rms_idle, zcr_idle, rms_high, zcr_high])

	# 3. L4 (4 cilindros) con escape libre vs con silenciador (has_muffler)
	synth.configure([0.0, PI, 2.0 * PI, 3.0 * PI], false, false)
	synth.rpm = 2400.0
	synth.throttle = 0.8
	var buf_open := synth.synthesize_frames(2048)
	var zcr_open: int = _count_zero_crossings(buf_open)

	synth.configure([0.0, PI, 2.0 * PI, 3.0 * PI], true, false)
	synth.rpm = 2400.0
	synth.throttle = 0.8
	var buf_muffled := synth.synthesize_frames(2048)
	var zcr_muffled: int = _count_zero_crossings(buf_muffled)
	assert(zcr_open > zcr_muffled, "Escape libre debe conservar más armónicos agudos que silenciado (%d > %d)" % [zcr_open, zcr_muffled])
	print("   ✅ L4 Escape libre vs Silenciador: ZCR %d > %d" % [zcr_open, zcr_muffled])

	synth.free()
	print("=== Gate M3 superado exitosamente ✅ ===\n")
	quit(0)

static func _calc_rms(buf: PackedVector2Array) -> float:
	var sum_sq: float = 0.0
	for v in buf:
		sum_sq += v.x * v.x
	return sqrt(sum_sq / float(maxi(1, buf.size())))

static func _count_zero_crossings(buf: PackedVector2Array) -> int:
	var count: int = 0
	for i in range(1, buf.size()):
		if (buf[i - 1].x < 0.0 and buf[i].x >= 0.0) or (buf[i - 1].x >= 0.0 and buf[i].x < 0.0):
			count += 1
	return count
