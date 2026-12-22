## aileron_provider.gd — T3 · PART_AILERON (388)
## Superficie de control que genera un PAR DE ALABEO (roll) alrededor del eje
## forward del chasis.
##
##   τ_roll = force_output · input_lateral · v²_norm
##   input_lateral = steer (state)      → -1 izquierda, +1 derecha
##   v²_norm       = clamp((speed_abs/30)², 0, 1.5)
##
## Convención de ejes: +X = derecha, +Y = arriba, -Z = adelante.
## El par se aplica sobre el eje forward del chasis (+Z local ≈ hacia atrás).
## Un par negativo sobre +Z eleva el ala derecha, que es lo que se espera al
## girar a la derecha (steer > 0).
##
## ORIENTACIÓN (`local_basis`): el montaje se resuelve con el eje de alabeo del
## bloque (local_basis · +Z) proyectado sobre el eje lateral del chasis. Un
## alerón montado invertido (misma línea, sentido opuesto) invierte el par.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")
const AeroCommon = preload("res://driving/blocks/aero/aero_common.gd")

const PART_AILERON: int = 388

## Normal de la superficie del alerón, en coordenadas locales del bloque.
## Es el eje que decide el montaje: boca arriba (+Y) o invertido (-Y).
const SURFACE_NORMAL_LOCAL := Vector3(0.0, 1.0, 0.0)
## Up del chasis en coordenadas locales del chasis.
const CHASSIS_UP := Vector3(0.0, 1.0, 0.0)
## Respaldo si el alerón va montado de canto (normal horizontal).
const SURFACE_FWD_LOCAL := Vector3(0.0, 0.0, 1.0)
const CHASSIS_FWD := Vector3(0.0, 0.0, 1.0)

## Par de alabeo aplicado en el último tick (N·m).
var last_torque: float = 0.0
## Eje de alabeo efectivo en mundo (útil para HUD/tests).
var last_axis: Vector3 = Vector3.ZERO

func get_provider_id() -> String:
	return "aero_aileron"

func apply(_delta: float, state: Dictionary) -> void:
	last_torque = 0.0
	last_axis = Vector3.ZERO
	if chassis == null or not chassis.is_inside_tree():
		return
	if config == null or part_type != PART_AILERON:
		return

	var v2: float = AeroCommon.speed_factor(state)
	if v2 <= 0.0:
		return

	var steer: float = AeroCommon.axis_input(float(state.get("steer", 0.0)))
	if is_zero_approx(steer):
		return

	var magnitude: float = PartData.get_props(part_type).force_output * steer * v2
	if is_zero_approx(magnitude):
		return

	# Signo de montaje: la normal del alerón contra el up del chasis. Ambos en
	# espacio local del chasis → invariante a la actitud del vehículo.
	var sign_mount: float = AeroCommon.orientation_sign(
		local_basis, SURFACE_NORMAL_LOCAL, CHASSIS_UP,
		SURFACE_FWD_LOCAL, CHASSIS_FWD
	)

	# Eje de alabeo en mundo: el propio eje forward del chasis.
	var roll_axis: Vector3 = AeroCommon.chassis_axis_world(chassis, Vector3(0.0, 0.0, 1.0))
	var torque_vec: Vector3 = -roll_axis * magnitude
	if sign_mount < 0.0:
		torque_vec = -torque_vec

	last_torque = torque_vec.dot(roll_axis)
	last_axis = roll_axis
	apply_torque(torque_vec)

func get_telemetry() -> Dictionary:
	return {
		"torque_nm": last_torque,
		"force_n": 0.0,
	}
