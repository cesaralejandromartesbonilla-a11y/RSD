## water_turbine_provider.gd — PART_WATER_TURBINE (401)
## Turbina / motor de agua: ejerce empuje en dirección local (-Z adelante)
## únicamente cuando está sumergida en un WaterVolume y el jugador acelera
## (o da reversa con throttle negativo).
##
## Agua F4: las 3 aspas (`Rotor` en la malla) giran proporcionalmente al
## throttle y, al estar sumergida con empuje, emite una estela de espuma.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")
const WaterVolumeScript = preload("res://water/water_volume.gd")
const WaterWakeFxScript = preload("res://water/water_wake_fx.gd")

const DEFAULT_RADIUS: float = 0.55
## Velocidad angular del rotor a throttle pleno (rad/s).
const ROTOR_SPIN_RATE: float = 30.0
## Empuje mínimo (N) para considerar que hay chorro y emitir estela.
const WAKE_MIN_FORCE: float = 8.0

var _max_force: float = 1200.0
var _radius: float = DEFAULT_RADIUS
var _last_force: float = 0.0
var _submerged: bool = false

var _rotor: Node3D = null
var _rotor_angle: float = 0.0
var _wake: WaterWakeFxScript = null

func get_provider_id() -> String:
	return "water_turbine"

func setup(_ctx: Dictionary) -> void:
	var props := PartData.get_props(part_type)
	_max_force = maxf(props.force_output, 0.0)
	_radius = maxf(props.effect_radius, 0.15)

func apply(delta: float, state: Dictionary) -> void:
	_last_force = 0.0
	_submerged = false
	if chassis == null or not chassis.is_inside_tree() or _max_force <= 0.0:
		_stop_fx()
		return
	var throttle: float = float(state.get("throttle", 0.0))
	_spin_rotor(delta, throttle)
	# Cualquier salida temprana deja la estela apagada este tick.
	if _wake != null and is_instance_valid(_wake):
		_wake.set_active(false)
	if absf(throttle) <= 0.05:
		return
	var vol = WaterVolumeScript.find_for(chassis)
	if vol == null:
		return
	var world_pos: Vector3 = chassis.global_transform * local_pos
	var q = vol.query_at(world_pos)
	if not q.is_underwater:
		return
	_submerged = true
	_ensure_wake()
	var sub_frac: float = clampf(q.depth / _radius, 0.25, 1.0)
	var f: float = _max_force * sub_frac * clampf(throttle, -1.0, 1.0)
	if absf(f) <= 0.01:
		return
	apply_force_at_mount(thrust_direction() * f)
	_last_force = f

	if absf(f) >= WAKE_MIN_FORCE and _wake != null and is_instance_valid(_wake):
		_wake.update_at(world_pos, -thrust_direction(), absf(throttle) * sub_frac)
		_wake.set_active(true)

func get_telemetry() -> Dictionary:
	return {
		"force_n": _last_force,
		"active": _submerged and absf(_last_force) > 0.01,
		"submerged": _submerged,
	}

# ─── Presentación (Agua F4) ────────────────────────────────────────────────

## Gira el rotor de la malla proporcionalmente al throttle. Funciona aunque la
## turbina esté fuera del agua: es una animación del motor, no del empuje.
func _spin_rotor(delta: float, throttle: float) -> void:
	_ensure_rotor()
	if _rotor == null or not is_instance_valid(_rotor):
		return
	_rotor_angle = fmod(_rotor_angle + throttle * ROTOR_SPIN_RATE * maxf(delta, 0.0001), TAU)
	_rotor.rotation.z = _rotor_angle

func _ensure_rotor() -> void:
	if _rotor != null and is_instance_valid(_rotor):
		return
	if visual_node == null or not is_instance_valid(visual_node):
		return
	_rotor = visual_node.get_node_or_null("Rotor") as Node3D

## Crea la estela bajo el vehículo la primera vez que hace falta. El nodo vive
## fuera de este provider: se libera al liberarse el vehículo.
func _ensure_wake() -> void:
	if _wake != null and is_instance_valid(_wake):
		return
	if chassis == null or not chassis.is_inside_tree():
		return
	var parent: Node = chassis.get_parent()
	if parent == null:
		return
	_wake = WaterWakeFxScript.create(parent, chassis.global_position)

func _stop_fx() -> void:
	if _wake != null and is_instance_valid(_wake):
		_wake.set_active(false)