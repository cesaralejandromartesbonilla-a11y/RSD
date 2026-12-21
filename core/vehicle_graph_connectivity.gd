## vehicle_graph_connectivity.gd
## Reglas puras de conexión mecánica estructural entre piezas del vehículo
## (engranajes, ruedas, ejes, motores, suspensiones y frenos).

class_name VehicleGraphConnectivity
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")

static func can_parts_mechanically_connect(a: PartConfig, b: PartConfig) -> bool:
	if a == null or b == null:
		return false

	var a_gear: bool = PartData.is_gear(a.part_type)
	var b_gear: bool = PartData.is_gear(b.part_type)
	var a_wheel: bool = PartData.is_wheel(a.part_type)
	var b_wheel: bool = PartData.is_wheel(b.part_type)
	var a_struct: bool = PartData.is_structure(a.part_type)
	var b_struct: bool = PartData.is_structure(b.part_type)

	if (a_gear and (b_struct or b_wheel)) or (b_gear and (a_struct or a_wheel)):
		return false
	if a_wheel and (PartData.is_suspension(b.part_type) or PartData.is_brake(b.part_type)):
		return is_axle_mounting_wheel(b, a)
	if b_wheel and (PartData.is_suspension(a.part_type) or PartData.is_brake(a.part_type)):
		return is_axle_mounting_wheel(a, b)
	if (a_wheel and (b_struct or b_gear)) or (b_wheel and (a_struct or a_gear)):
		return false
	if a_gear and b_gear:
		return false
	if a_wheel and b_wheel:
		return false
	if a_gear and PartData.is_axle(b.part_type):
		return is_axle_mounting_gear(b, a)
	if b_gear and PartData.is_axle(a.part_type):
		return is_axle_mounting_gear(a, b)
	if a_wheel and PartData.is_axle(b.part_type):
		return is_axle_mounting_wheel(b, a)
	if b_wheel and PartData.is_axle(a.part_type):
		return is_axle_mounting_wheel(a, b)
	return true

static func is_axle_mounting_gear(axle: PartConfig, gear: PartConfig) -> bool:
	var g_fwd := Vector3(PartConfig.get_direction_vector(gear.direction))
	var a_fwd := Vector3(PartConfig.get_direction_vector(axle.direction))
	if not g_fwd.cross(a_fwd).is_zero_approx():
		return false
	var diff := Vector3(gear.position - axle.position)
	if not diff.cross(g_fwd).is_zero_approx():
		return false
	var half_len: int = maxi(1, axle.length_in_voxels) / 2
	return absf(diff.dot(g_fwd)) <= float(half_len + 1)

static func is_axle_mounting_wheel(axle: PartConfig, wheel: PartConfig) -> bool:
	var a_fwd := Vector3(PartConfig.get_direction_vector(axle.direction))
	var diff := Vector3(wheel.position - axle.position)
	if not diff.cross(a_fwd).is_zero_approx():
		return false
	var half_len: int = maxi(1, axle.length_in_voxels) / 2
	return absf(diff.dot(a_fwd)) <= float(half_len + 3)

static func is_motor_mounting_gear(motor: PartConfig, gear: PartConfig) -> bool:
	var m_fwd := Vector3(PartConfig.get_direction_vector(motor.direction))
	var g_fwd := Vector3(PartConfig.get_direction_vector(gear.direction))
	if not m_fwd.cross(g_fwd).is_zero_approx():
		return false
	var delta := Vector3(gear.position - motor.position)
	if not delta.cross(m_fwd).is_zero_approx():
		return false
	var along: float = delta.dot(m_fwd)
	return along >= -0.5 and along <= 3.5
