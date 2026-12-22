## wing_fin_provider.gd — T3 · PART_WING_FIN (389)
## Deriva / superficie vertical que genera un PAR DE GUIÑADA (yaw) alrededor
## del eje up del chasis.
##
##   τ_yaw = force_output · input_lateral · v²_norm
##   input_lateral = steer (state)
##   v²_norm       = clamp((speed_abs/30)², 0, 1.5)
##
## Convención de ejes: +X = derecha, +Y = arriba, -Z = adelante.
## Un yaw positivo (regla de la mano derecha sobre +Y) gira el morro a la
## IZQUIERDA. Con steer > 0 (derecha) el par de guiñada debe ser por tanto
## negativo sobre +up.
##
## ORIENTACIÓN: la deriva es una superficie vertical cuyo normal es "right"
## (local_basis · +X). Montada invertida (normal girada 180°) el par se
## invierte. Si el bloque está tumbado (normal vertical, degenerada) se cae
## al eje "forward" como respaldo.

extends "res://driving/blocks/force_provider.gd"

const PartData = preload("res://core/part_data.gd")
const AeroCommon = preload("res://driving/blocks/aero/aero_common.gd")

const PART_WING_FIN: int = 389

## Normal de la superficie de la deriva, en coordenadas locales del bloque.
const FIN_NORMAL_LOCAL := Vector3(1.0, 0.0, 0.0)
## Eje derecho del chasis en coordenadas locales del chasis.
const CHASSIS_RIGHT := Vector3(1.0, 0.0, 0.0)
## Respaldo si la deriva está montada tumbada.
const FIN_FWD_LOCAL := Vector3(0.0, 0.0, 1.0)
const CHASSIS_FWD := Vector3(0.0, 0.0, 1.0)

## Último par aplicado (N·m), proyectado sobre el up del chasis.
var last_torque: float = 0.0

func get_provider_id() -> String:
	return "aero_wing_fin"

func apply(_delta: float, state: Dictionary) -> void:
	last_torque = 0.0
	if chassis == null or not chassis.is_inside_tree():
		return
	if config == null or part_type != PART_WING_FIN:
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

	var sign_mount: float = AeroCommon.orientation_sign(
		local_basis, FIN_NORMAL_LOCAL, CHASSIS_RIGHT, FIN_FWD_LOCAL, CHASSIS_FWD
	)

	var up_axis: Vector3 = AeroCommon.chassis_up_world(state)
	var torque_vec: Vector3 = -up_axis * magnitude
	if sign_mount < 0.0:
		torque_vec = -torque_vec

	last_torque = torque_vec.dot(up_axis)
	apply_torque(torque_vec)

func get_telemetry() -> Dictionary:
	return {
		"torque_nm": last_torque,
		"force_n": 0.0,
	}
