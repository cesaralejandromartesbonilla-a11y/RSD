## water_splash_fx.gd — Salpicadura de entrada al agua (Agua F4).
##
## Nodo efímero y autosuficiente: se crea en el punto de contacto, emite una
## ráfaga de partículas y un golpe de audio 100 % procedural, y se libera solo.
## No depende del chasis ni de la cámara, así que sirve igual en Sim y Arcade.
##
## ── Audio procedural ──────────────────────────────────────────────────────
## `build_splash_stream()` sintetiza PCM de 16 bits (ruido filtrado con
## envolvente exponencial + un "plop" grave). Se cachea en una estática: solo
## se sintetiza una vez por sesión, sin archivos de audio en disco.
##
## ── Por qué Node3D y no hijo del chasis ───────────────────────────────────
## La salpicadura debe quedarse en el punto donde el vehículo tocó el agua.
## Colgarla del chasis la haría viajar con él y perdería el efecto.

class_name WaterSplashFx
extends Node3D

## Duración total del efecto (partículas + audio) antes de autoliberarse.
const EFFECT_LIFETIME := 1.8
## Fuerza mínima/máxima del splash (adimensional).
const MIN_STRENGTH := 0.35
const MAX_STRENGTH := 1.8

static var _cached_stream: AudioStreamWAV = null

var _strength: float = 1.0
var _particles: CPUParticles3D = null
var _audio: AudioStreamPlayer3D = null

## Posición en la que realmente se emitió la ráfaga (telemetría de test).
## Es la prueba de que el emisor ya estaba colocado antes del `restart()`.
var emitted_at: Vector3 = Vector3.ZERO

## ¿Debe dispararse una salpicadura con esta transición de profundidad?
## `was_underwater` es el estado del tick anterior y `is_underwater` el actual.
static func should_splash(was_underwater: bool, is_underwater: bool) -> bool:
	return is_underwater and not was_underwater

## Intensidad 0.35..1.8 a partir de la velocidad de impacto.
## La componente vertical manda (caída), pero una entrada rasante rápida
## también salpica: se suman ambas normalizadas.
static func strength_for(vertical_speed: float, horizontal_speed: float) -> float:
	var impact: float = absf(vertical_speed) / 8.0 + horizontal_speed / 25.0
	return clampf(impact, MIN_STRENGTH, MAX_STRENGTH)

## Crea y añade la salpicadura a `parent` en `world_pos`.
## Devuelve el nodo, o null si no hay padre válido.
## (Sin `class_name` en la firma: el script se instancia por ruta para no
## depender de que el índice global de clases ya esté construido.)
static func spawn(parent: Node, world_pos: Vector3, strength: float = 1.0):
	if parent == null:
		return null
	var fx = load("res://water/water_splash_fx.gd").new()
	fx.name = "WaterSplashFx"
	fx._strength = clampf(strength, MIN_STRENGTH, MAX_STRENGTH)
	parent.add_child(fx)
	if fx.is_inside_tree():
		fx.global_position = world_pos
	else:
		fx.position = world_pos
	# IMPORTANTE: emitir DESPUÉS de colocar el nodo. Las partículas usan
	# `local_coords = false`, así que su posición de mundo queda congelada al
	# emitirse: si se arranca en `_ready()` (nodo aún en 0,0,0) la ráfaga
	# aparece lejos del vehículo.
	fx.start()
	return fx

func _ready() -> void:
	_build_particles()
	_build_audio()
	var tree := get_tree()
	if tree != null:
		tree.create_timer(EFFECT_LIFETIME, false).timeout.connect(queue_free)

## Arranca la ráfaga y el audio. Debe llamarse con el nodo ya posicionado.
func start() -> void:
	emitted_at = global_position
	if _particles != null:
		_particles.restart()
		_particles.emitting = true
	if _audio != null:
		_audio.play()

# ─── Construcción ──────────────────────────────────────────────────────────

func _build_particles() -> void:
	var p := CPUParticles3D.new()
	p.name = "SplashParticles"
	p.amount = int(clampf(18.0 + 22.0 * _strength, 12.0, 48.0))
	p.lifetime = 0.85
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 42.0
	p.initial_velocity_min = 2.0 * _strength
	p.initial_velocity_max = 5.5 * _strength
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.8
	p.local_coords = false
	# Se arranca en `start()` una vez colocado el nodo.
	p.emitting = false

	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	p.mesh = quad

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.86, 0.94, 1.0, 0.85)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	p.material_override = mat

	add_child(p)
	_particles = p

func _build_audio() -> void:
	var a := AudioStreamPlayer3D.new()
	a.name = "SplashAudio"
	a.stream = build_splash_stream()
	a.unit_size = 8.0
	a.max_distance = 70.0
	a.volume_db = linear_to_db(clampf(0.45 + 0.35 * _strength, 0.2, 1.0))
	add_child(a)
	_audio = a

# ─── Audio procedural ──────────────────────────────────────────────────────

## Sintetiza (y cachea) el golpe de agua. Expuesto para tests headless.
static func build_splash_stream() -> AudioStreamWAV:
	if _cached_stream != null:
		return _cached_stream
	const RATE := 22050
	const DURATION := 0.45
	var count: int = int(RATE * DURATION)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var lp: float = 0.0
	for i in count:
		var t: float = float(i) / float(RATE)
		# Envolvente: ataque rápido y caída exponencial.
		var env: float = exp(-t * 9.0) * (1.0 - exp(-t * 120.0))
		# Ruido con filtro paso-bajo de un polo: agua, no estática.
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		var plop: float = sin(TAU * 90.0 * t) * exp(-t * 18.0) * 0.35
		var sample: float = clampf((lp * 0.85 + plop) * env, -1.0, 1.0)
		var v: int = int(sample * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	_cached_stream = wav
	return wav