## spoiler_provider.gd — T3 · PART_SPOILER (390)
## Superficie que genera DOWNFORCE (empuje hacia abajo) en su punto de montaje
## más un arrastre extra (drag) proporcional a v².
##
##   F_down = force_output · sign_span · v²_norm   (dirección -up global)
##   F_drag = -k_drag · v · |v|                    (dirección opuesta al flujo)
##
##   v²_norm = clamp((speed_abs/30)², 0, 1.5)
##   k_drag  = force_output · DRAG_RATIO / REFERENCE_SPEED²
##
## Con REFERENCE_SPEED = 30 m/s: a 30 m/s el drag extra es exactamente
## DRAG_RATIO · force_output (35 % del downforce base).
##
## ORIENTACIÓN: `local_basis` decide el SIGNO de la sustentación. Un spoiler
## con la normal (local_basis · +Y) alineada con el up del chasis empuja hacia
## -up (downforce); montado boca abajo, la superficie trabaja al revés y genera
## sustentación. El drag inducido invierte su sentido con el montaje.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")
const AeroCommon = preload("res://driving/blocks/aero/aero_common.gd")

const PART_SPOILER: int = 390

## Normal de la superficie del spoiler, en coordenadas locales del bloque.
const SURFACE_NORMAL_LOCAL := Vector3(0.0, 1.0, 0.0)
## Up del chasis en coordenadas locales del chasis.
const CHASSIS_UP := Vector3(0.0, 1.0, 0.0)
## Respaldo si el spoiler está montado de canto (normal horizontal).
const SURFACE_FWD_LOCAL := Vector3(0.0, 0.0, 1.0)
const CHASSIS_FWD := Vector3(0.0, 0.0, 1.0)

## Fracción de force_output que el spoiler añade como arrastre a 30 m/s.
const DRAG_RATIO: float = 0.35

## Última fuerza vertical aplicada (N), con signo: negativa = downforce.
var last_downforce_n: float = 0.0
## Último arrastre aplicado (N, magnitud).
var last_drag_n: float = 0.0

func get_provider_id() -> String:
	return "aero_spoiler"

func apply(_delta: float, state: Dictionary) -> void:
	last_downforce_n = 0.0
	last_drag_n = 0.0
	if chassis == null or not chassis.is_inside_tree():
		return
	if config == null or part_type != PART_SPOILER:
		return

	var speed_abs: float = absf(float(state.get("speed_abs", 0.0)))
	var v2: float = AeroCommon.speed_factor_from(speed_abs)
	if v2 <= 0.0:
		return

	# Up del chasis (fallback +Y si el state no lo trae): define el eje de
	# sustentación para que un vehículo volcado no reciba empuje "hacia arriba
	# del mundo" sino hacia arriba de su propia carrocería.
	var up_axis: Vector3 = AeroCommon.chassis_up_world(state)

	# ─── Downforce ─────────────────────────────────────────────────────────
	var sign_span: float = AeroCommon.orientation_sign(
		local_basis, SURFACE_NORMAL_LOCAL, CHASSIS_UP,
		SURFACE_FWD_LOCAL, CHASSIS_FWD
	)
	var force_output: float = PartData.get_props(part_type).force_output
	var down_mag: float = force_output * v2
	var down_force: Vector3 = -up_axis * down_mag
	if sign_span < 0.0:
		# Montado invertido: la superficie trabaja en el sentido contrario.
		down_force = -down_force
	apply_force_at_mount(down_force)
	last_downforce_n = down_force.dot(up_axis)

	# ─── Drag adicional (opone SIEMPRE la velocidad real del punto) ────────
	# NOTA: el drag NO se invierte con el montaje. Aerodinámicamente el
	# arrastre opone el flujo con independencia de cómo esté orientada la
	# superficie; invertirlo convertía un spoiler boca abajo en un propulsor.
	var vel: Vector3 = state.get("velocity", Vector3.ZERO) as Vector3
	if vel.length_squared() > AeroCommon.MIN_SPEED * AeroCommon.MIN_SPEED:
		var k_drag: float = (force_output * DRAG_RATIO) \
			/ (AeroCommon.REFERENCE_SPEED * AeroCommon.REFERENCE_SPEED)
		var drag_force: Vector3 = -vel.normalized() * (k_drag * vel.length_squared())
		apply_force_at_mount(drag_force)
		last_drag_n = drag_force.length()

func get_telemetry() -> Dictionary:
	return {
		"torque_nm": 0.0,
		"force_n": last_downforce_n,
		"drag_n": last_drag_n,
	}
