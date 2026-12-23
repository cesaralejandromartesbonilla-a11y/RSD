## water_wake_fx.gd — Estela de espuma para propulsores náuticos (Agua F4).
##
## Un `CPUParticles3D` continuo que vive bajo el vehículo y se reutiliza cada
## tick. Los providers 401/402 lo crean de forma perezosa la primera vez que
## se sumergen y lo encienden/apagan con `set_active()`.
##
## `local_coords = false` es intencionado: las partículas quedan en el mundo y
## el emisor las va dejando atrás, que es exactamente una estela.

class_name WaterWakeFx
extends Node3D

## Emisor interno (expuesto para tests).
var particles: CPUParticles3D = null

var _active: bool = false
var _intensity: float = 0.0
var _backward: Vector3 = Vector3.BACK

## Crea la estela bajo `parent` en `world_pos`. Devuelve null sin padre válido.
## (Instanciado por ruta para no depender del índice global de `class_name`.)
static func create(parent: Node, world_pos: Vector3):
	if parent == null:
		return null
	var fx = load("res://water/water_wake_fx.gd").new()
	fx.name = "WaterWakeFx"
	parent.add_child(fx)
	if fx.is_inside_tree():
		fx.global_position = world_pos
	else:
		fx.position = world_pos
	return fx

func _ready() -> void:
	_build()

func _build() -> void:
	if particles != null:
		return
	var p := CPUParticles3D.new()
	p.name = "FoamParticles"
	p.amount = 14
	p.lifetime = 1.1
	p.one_shot = false
	p.explosiveness = 0.0
	p.direction = Vector3.UP
	p.spread = 26.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.4
	p.gravity = Vector3(0.0, -3.5, 0.0)
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.2
	p.local_coords = false
	p.emitting = false

	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	p.mesh = quad

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.92, 0.97, 1.0, 0.55)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	p.material_override = mat

	add_child(p)
	particles = p
	_apply_emitting()

## Enciende/apaga la estela. El emisor sólo emite si está activo y tiene
## intensidad (> 0.05).
func set_active(active: bool) -> void:
	_active = active
	_apply_emitting()

func is_active() -> bool:
	return _active and _intensity > 0.05

## Reposiciona el emisor y orienta la espuma hacia atrás.
## `intensity` 0..1 (throttle × inmersión).
func update_at(world_pos: Vector3, backward: Vector3, intensity: float) -> void:
	global_position = world_pos
	_intensity = clampf(intensity, 0.0, 1.0)
	if backward.length_squared() > 0.0001:
		_backward = backward.normalized()
	if particles != null:
		particles.direction = _backward
		particles.initial_velocity_min = 0.8 + 0.6 * _intensity
		particles.initial_velocity_max = 1.6 + 2.2 * _intensity
	_apply_emitting()

func _apply_emitting() -> void:
	if particles != null:
		particles.emitting = _active and _intensity > 0.05