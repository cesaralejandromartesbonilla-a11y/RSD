## part_port_spec.gd
## Contrato de puertos explícitos para motores, tanques, pistones y máquinas de factoría.
## Define tipos de puerto, compatibilidad, códigos de color y offsets locales
## respetando el armazón cúbico con túnel pasante coaxial en Z.

class_name PartPortSpec
extends RefCounted

enum PortType {
	AXIS            = 0,  ## Eje motriz pasante (coaxial Z)
	FLUID_FUEL      = 1,  ## Combustible líquido (tanque -> motor combustión/V/rotativo)
	FLUID_AIR       = 2,  ## Aire comprimido (compresor -> motor neumático)
	FLUID_HYDRAULIC = 3,  ## Presión hidráulica (bomba -> pistón/actuador)
	ITEM_DUCT       = 4,  ## Ducto logístico flexible (menas/ítems entre máquinas)
	FLUID_WATER     = 5,  ## Agua / fluido refrigerante o tanque modular
	DATA_BUS        = 6,  ## Manguera de datos/señales entre islas o sub-cuerpos
}

enum MotorFamily {
	NONE       = 0,
	ELECTRIC   = 1,
	COMBUSTION = 2,
	V_ENGINE   = 3,
	ROTARY     = 4,
	PNEUMATIC  = 5,
}

class PortDef:
	var port_id: String = ""
	var port_type: int = PortType.AXIS
	var local_offset: Vector3 = Vector3.ZERO
	var local_normal: Vector3 = Vector3.UP
	var is_input: bool = true

	func _init(p_id: String, p_type: int, p_offset: Vector3, p_normal: Vector3, p_input: bool = true) -> void:
		port_id = p_id
		port_type = p_type
		local_offset = p_offset
		local_normal = p_normal.normalized()
		is_input = p_input

static func get_port_color(port_type: int) -> Color:
	match port_type:
		PortType.AXIS:            return Color(0.75, 0.78, 0.82) # Acero
		PortType.FLUID_FUEL:      return Color(0.95, 0.48, 0.12) # Naranja combustible
		PortType.FLUID_AIR:       return Color(0.20, 0.78, 0.95) # Cian aire comprimido
		PortType.FLUID_HYDRAULIC: return Color(0.88, 0.20, 0.35) # Rojo hidráulico
		PortType.ITEM_DUCT:       return Color(0.92, 0.78, 0.18) # Amarillo industrial
		PortType.FLUID_WATER:     return Color(0.15, 0.58, 0.96) # Azul agua
		PortType.DATA_BUS:        return Color(0.15, 0.92, 0.65) # Cian-verde datos
	return Color.WHITE

static func get_port_label(port_type: int) -> String:
	match port_type:
		PortType.AXIS:            return "Eje Motriz"
		PortType.FLUID_FUEL:      return "Combustible"
		PortType.FLUID_AIR:       return "Aire Comprimido"
		PortType.FLUID_HYDRAULIC: return "Hidráulica"
		PortType.ITEM_DUCT:       return "Ducto Ítems"
		PortType.FLUID_WATER:     return "Agua"
		PortType.DATA_BUS:        return "Bus de Datos"
	return "Desconocido"

static func are_ports_compatible(type_a: int, type_b: int) -> bool:
	if type_a == PortType.AXIS or type_b == PortType.AXIS:
		return false
	return type_a == type_b

static func get_motor_family(part_type: int) -> int:
	match part_type:
		23, 29, 30, 60, 61, 62, 63, 64, 81, 113, 195, 196:
			return MotorFamily.ELECTRIC
		58, 59, 78, 112, 119, 120, 121, 189:
			return MotorFamily.COMBUSTION
		260, 304, 312:
			return MotorFamily.V_ENGINE
		201, 202:
			return MotorFamily.ROTARY
		123, 124, 125:
			return MotorFamily.PNEUMATIC
	return MotorFamily.NONE

## Retorna los puertos explícitos de una pieza en espacio local (respetando cubo cell_size).
static func get_ports_for_part(part_type: int, cell_size: float = 0.5) -> Array[PortDef]:
	var ports: Array[PortDef] = []
	var half: float = cell_size * 0.46
	var family: int = get_motor_family(part_type)

	if family != MotorFamily.NONE:
		# Todos los motores comparten salida de eje pasante coaxial en +Z/-Z
		ports.append(PortDef.new("axis_front", PortType.AXIS, Vector3(0.0, 0.0, half), Vector3.BACK, false))
		match family:
			MotorFamily.COMBUSTION, MotorFamily.V_ENGINE, MotorFamily.ROTARY:
				# Puerto de combustible en lateral izquierdo (-X) evitando el túnel central Z
				ports.append(PortDef.new("fuel_in", PortType.FLUID_FUEL, Vector3(-half, cell_size * 0.18, 0.0), Vector3.LEFT, true))
			MotorFamily.PNEUMATIC:
				# Puerto de aire comprimido en lateral izquierdo (-X)
				ports.append(PortDef.new("air_in", PortType.FLUID_AIR, Vector3(-half, cell_size * 0.18, 0.0), Vector3.LEFT, true))
		return ports

	# Tanque de fluidos modular (375): puerto de agua
	if part_type == 375:
		ports.append(PortDef.new("water_io", PortType.FLUID_WATER, Vector3(-half, 0.0, 0.0), Vector3.LEFT, true))
		return ports

	# Conector de datos entre islas (376)
	if part_type == 376:
		ports.append(PortDef.new("data_bus", PortType.DATA_BUS, Vector3(0.0, half, 0.0), Vector3.UP, true))
		return ports

	# Motores de combustión modulares (370: Base Cárter, 371: Cilindro, 372: Culata/Tapadera)
	if part_type in [370, 371, 372]:
		if part_type == 370:
			ports.append(PortDef.new("axis_front", PortType.AXIS, Vector3(0.0, 0.0, half), Vector3.BACK, false))
		ports.append(PortDef.new("fuel_in", PortType.FLUID_FUEL, Vector3(-half, 0.0, 0.0), Vector3.LEFT, true))
		return ports

	# Máquinas de factoría (360..365): puertos logísticos de entrada (-Z) y salida (+Z)
	if part_type >= 360 and part_type <= 365:
		ports.append(PortDef.new("duct_in", PortType.ITEM_DUCT, Vector3(0.0, 0.0, -half), Vector3.FORWARD, true))
		ports.append(PortDef.new("duct_out", PortType.ITEM_DUCT, Vector3(0.0, 0.0, half), Vector3.BACK, false))
		return ports

	# Frenos y Pistones hidráulicos
	if part_type in [235, 236, 237, 92, 139, 140]:
		ports.append(PortDef.new("hydraulic_in", PortType.FLUID_HYDRAULIC, Vector3(-half, 0.0, 0.0), Vector3.LEFT, true))

	return ports
