## engine_audio_synth.gd
## Sintetizador matemático de audio en tiempo real para motores de combustión modulares.
## Usa AudioStreamGenerator (cero archivos WAV) calculando pulsos de encendido en 4 tiempos,
## armónicos modulados por carga (throttle) y filtro paso-bajo según colector de escape.

class_name EngineAudioSynth
extends AudioStreamPlayer3D

@export var mix_rate_hz: float = 22050.0
@export var master_gain: float = 0.42

var rpm: float = 800.0
var throttle: float = 0.0
var has_muffler: bool = false
var is_electric: bool = false
var firing_phases: Array[float] = [0.0]

var _playback: AudioStreamGeneratorPlayback = null
var _crank_phase: float = 0.0
var _tone_phase: float = 0.0
var _lp_state: float = 0.0
var _cyl_envelopes: Array[float] = [0.0]

func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = mix_rate_hz
	gen.buffer_length = 0.08
	stream = gen
	max_distance = 65.0
	unit_size = 6.0
	play()
	_playback = get_stream_playback() as AudioStreamGeneratorPlayback

func configure(p_firing_phases: Array[float], p_has_muffler: bool, p_is_electric: bool = false) -> void:
	if p_firing_phases.is_empty():
		firing_phases = [0.0]
	else:
		firing_phases = p_firing_phases.duplicate()
	has_muffler = p_has_muffler
	is_electric = p_is_electric
	_cyl_envelopes.resize(firing_phases.size())
	_cyl_envelopes.fill(0.0)

func _process(_delta: float) -> void:
	if _playback == null:
		_playback = get_stream_playback() as AudioStreamGeneratorPlayback
		if _playback == null:
			return
	var avail: int = _playback.get_frames_available()
	if avail <= 0:
		return
	var frames := synthesize_frames(mini(avail, 1024))
	for f in frames:
		_playback.push_frame(f)

## Sintetiza un bloque de muestras PCM estéreo (también invocable directamente en tests headless).
func synthesize_frames(num_frames: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(num_frames)
	if num_frames <= 0:
		return out

	if _cyl_envelopes.size() != firing_phases.size():
		_cyl_envelopes.resize(firing_phases.size())
		_cyl_envelopes.fill(0.0)

	var safe_rpm: float = clampf(rpm, 300.0, 9000.0)
	var safe_thr: float = clampf(throttle, 0.0, 1.0)
	var d_crank: float = (safe_rpm / 60.0) * TAU / mix_rate_hz
	var n_cyl: int = maxi(1, firing_phases.size())
	var f_comb: float = (safe_rpm / 60.0) * (float(n_cyl) * 0.5)
	var d_tone: float = maxf(25.0, f_comb) * TAU / mix_rate_hz
	var env_decay: float = exp(-1.0 / (0.022 * mix_rate_hz))
	var lp_alpha: float = lerpf(0.14, 0.34, safe_thr) if has_muffler else lerpf(0.32, 0.72, safe_thr)
	var amp_gain: float = master_gain * (0.45 + safe_thr * 0.55)

	for i in range(num_frames):
		var sample_raw: float = 0.0
		if is_electric:
			_tone_phase = fmod(_tone_phase + (safe_rpm / 60.0) * 6.0 * TAU / mix_rate_hz, TAU)
			sample_raw = (sin(_tone_phase) * 0.5 + sin(_tone_phase * 2.0) * 0.25) * (0.20 + safe_thr * 0.45)
		else:
			var prev_crank: float = _crank_phase
			_crank_phase = fmod(_crank_phase + d_crank, 4.0 * PI)
			_tone_phase = fmod(_tone_phase + d_tone, TAU)

			var pulse_sum: float = 0.0
			for c in range(n_cyl):
				var phi: float = firing_phases[c]
				var fired: bool = false
				if _crank_phase >= prev_crank:
					fired = (prev_crank <= phi and _crank_phase > phi)
				else:
					fired = (prev_crank <= phi or _crank_phase > phi)
				if fired:
					_cyl_envelopes[c] = 1.0
				else:
					_cyl_envelopes[c] *= env_decay
				pulse_sum += _cyl_envelopes[c]

			var env_avg: float = clampf(pulse_sum / maxf(1.0, float(n_cyl) * 0.45), 0.12, 1.35)
			var harmonics: float = (
				sin(_tone_phase) * 0.62
				+ sin(_tone_phase * 2.0) * (0.24 + safe_thr * 0.24)
				+ sin(_tone_phase * 3.0) * (0.10 + safe_thr * 0.18)
			)
			var air_noise: float = randf_range(-1.0, 1.0) * (0.04 + safe_thr * 0.09)
			sample_raw = (harmonics * env_avg + air_noise)

		_lp_state = lerpf(_lp_state, sample_raw, lp_alpha)
		var v: float = clampf(_lp_state * amp_gain, -0.95, 0.95)
		out[i] = Vector2(v, v)

	return out
