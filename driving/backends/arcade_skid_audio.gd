## arcade_skid_audio.gd — Audio de derrape/ruido de neumático (Arcade A4).
##
## Un único `AudioStreamPlayer3D` colgado del chasis con un bucle de ruido
## filtrado 100 % procedural (sin archivos). El backend Arcade lo enciende sólo
## cuando `is_drifting`; el tipo de superficie ajusta tono y volumen:
##
##   asfalto → siseo agudo y discreto        barro → grave y presente
##   tierra  → medio                          grava → medio-agudo
##
## El volumen se interpola (`move_toward`) para evitar clics al entrar/salir
## del derrape. `-80 dB` equivale a silencio; el player sigue reproduciendo
## pero inaudible (coste despreciable, sin gestión de estado frágil).

class_name ArcadeSkidAudio
extends RefCounted

const RATE: int = 22050
const LOOP_SECONDS: float = 0.6
## Pendiente de mezcla en dB/s.
const FADE_DB_PER_SEC: float = 240.0
const SILENCE_DB: float = -80.0

## pitch_scale y ganancia objetivo por superficie.
const SURFACE_PROFILE := {
	"asphalt": { "pitch": 1.25, "gain_db": -20.0 },
	"wet_asphalt": { "pitch": 1.15, "gain_db": -17.0 },
	"dirt": { "pitch": 0.85, "gain_db": -15.0 },
	"gravel": { "pitch": 1.05, "gain_db": -13.5 },
	"mud": { "pitch": 0.62, "gain_db": -10.0 },
	"grass": { "pitch": 0.75, "gain_db": -17.0 },
}

static var _cached_stream: AudioStreamWAV = null

var player: AudioStreamPlayer3D = null

## Cuelga el reproductor del chasis y lo deja en silencio.
func attach(chassis: Node3D) -> void:
	if chassis == null or not chassis.is_inside_tree():
		return
	if player != null and is_instance_valid(player):
		return
	player = AudioStreamPlayer3D.new()
	player.name = "ArcadeSkidAudio"
	player.stream = build_skid_stream()
	player.unit_size = 4.0
	player.max_distance = 30.0
	player.volume_db = SILENCE_DB
	chassis.add_child(player)
	player.play()

## `intensity` 0..1 (normalmente |v_lateral| normalizada).
func update(delta: float, drifting: bool, surface_type: String, intensity: float = 1.0) -> void:
	if player == null or not is_instance_valid(player):
		return
	var target_db: float = SILENCE_DB
	if drifting:
		var prof: Dictionary = SURFACE_PROFILE.get(surface_type, SURFACE_PROFILE["dirt"])
		player.pitch_scale = float(prof["pitch"])
		var boost: float = clampf((intensity - 0.5) * 8.0, -6.0, 4.0)
		target_db = float(prof["gain_db"]) + boost
	player.volume_db = move_toward(player.volume_db, target_db, FADE_DB_PER_SEC * maxf(delta, 0.0))

## ¿Está audible ahora mismo? (útil para tests/HUD)
func is_audible() -> bool:
	return player != null and is_instance_valid(player) and player.volume_db > -50.0

# ─── Audio procedural ──────────────────────────────────────────────────────

## Bucle de ruido filtrado. Expuesto para tests headless.
static func build_skid_stream() -> AudioStreamWAV:
	if _cached_stream != null:
		return _cached_stream
	var count: int = int(RATE * LOOP_SECONDS)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# Dos polos paso-bajo + un paso-alto suave: ruido "arenoso" sin zumbido.
	var lp1: float = 0.0
	var lp2: float = 0.0
	var prev: float = 0.0
	for i in count:
		var n: float = rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, n, 0.45)
		lp2 = lerpf(lp2, lp1, 0.25)
		var high: float = lp2 - prev * 0.35
		prev = lp2
		# Modulación leve para que el bucle no suene a plano perfecto.
		var am: float = 0.85 + 0.15 * sin(TAU * 7.0 * float(i) / float(RATE))
		var sample: float = clampf(high * am, -1.0, 1.0)
		var v: int = int(sample * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = data
	_cached_stream = wav
	return wav