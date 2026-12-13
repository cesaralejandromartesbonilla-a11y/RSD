## part_data.gd
## Propiedades físicas estáticas de cada tipo de pieza.
## Equivalente al sistema Part.MakePart() de Screw Drivers — los valores
## son estimaciones basadas en observación del juego; se ajustan en playtesting.

class_name PartData
extends RefCounted

# ─── Constantes de cuadrícula y micro-voxeles ──────────────────────────────
const SUBDIVISIONS: int = 3
const CELL_SIZE: float = 0.5
const MICRO_CELL_SIZE: float = 0.5 / 3.0  # ~0.166667 m
const MAX_EXTENDED_LENGTH: int = 50       # Límite máximo estricto para extensor (Etapa 2)

# ─── Estructura de datos por pieza ─────────────────────────────────────────
## Todas las propiedades físicas base de un tipo de pieza.
## Corresponde al "Diccionario de Propiedades Físicas Base" del documento de diseño.
class PhysicsProps:
	var mass:         float = 1.0    ## kg equivalente en el mundo del juego
	var max_health:   float = 100.0  ## puntos de vida
	var armor:        float = 0.0    ## absorción de daño directo
	var is_wheel:     bool  = false  ## ¿es una rueda? (afecta propagación de daño)
	var is_motor:     bool  = false  ## ¿genera torque?
	var is_gear:      bool  = false  ## ¿transmite torque?
	var is_axle:      bool  = false  ## ¿es un eje de transmisión?
	var is_structure: bool  = false  ## ¿es pieza estructural?
	var torque_output: float = 0.0   ## Nm máximo (0 si no es motor)
	var max_torque_limit: float = 0.0 ## Nm máximo antes de rotura por cizallamiento (engranajes)
	var gear_radius:   int  = 0      ## radio en unidades de grid (0 si no es engranaje)
	var category: int = 255          ## PartCategory

	func _init(m: float, hp: float, cat: int) -> void:
		mass = m; max_health = hp; category = cat

# ─── Tabla de propiedades ──────────────────────────────────────────────────
# Clave: valor del enum PartType
static var _table: Dictionary = {}
static var _initialized: bool = false

static func _build_table() -> void:
	if _initialized:
		return
	_initialized = true

	# ── Ejes ────────────────────────────────────────────────────────────────
	for t in [14, 15, 16, 17, 18, 19, 20, 138, 172]:  # AXIS 1x2..1x10
		var p := PhysicsProps.new(0.3 + (t - 14) * 0.05, 80.0, 1)  # CONNECTORS
		p.is_axle = true
		_table[t] = p

	# ── Engranajes ──────────────────────────────────────────────────────────
	_table[21] = _make_gear(0.4, 1)   # GEAR_8    radio 1
	_table[306] = _make_gear(0.7, 2)  # GEAR_16   radio 2
	_table[22] = _make_gear(1.0, 3)   # GEAR_24   radio 3
	_table[307] = _make_gear(1.4, 4)  # GEAR_32   radio 4
	_table[83] = _make_gear(1.8, 5)   # GEAR_40   radio 5

	# ── Motores eléctricos ──────────────────────────────────────────────────
	var elec := [23, 29, 30, 60, 61, 62, 63, 64, 81, 113, 195, 196]
	var torques := [20.0, 35.0, 55.0, 70.0, 90.0, 110.0, 130.0, 160.0,
	                15.0, 25.0, 80.0, 100.0]
	var masses_e := [1.2, 1.8, 2.5, 3.0, 3.8, 4.5, 5.0, 6.0,
	                 0.8, 1.0, 3.5, 4.0]
	for i in elec.size():
		var p := PhysicsProps.new(masses_e[i], 120.0, 3)  # ENGINES
		p.is_motor = true
		p.torque_output = torques[i]
		_table[elec[i]] = p

	# ── Motores de combustión ───────────────────────────────────────────────
	for data in [
		[58, 2.0, 150.0, 40.0],   # COMBUSTION_1
		[59, 3.0, 160.0, 70.0],   # COMBUSTION_2
		[78, 4.0, 175.0, 100.0],  # COMBUSTION_3
		[112, 5.5, 190.0, 140.0], # COMBUSTION_4
		[119, 3.5, 160.0, 80.0],  # REAL_2
		[120, 5.0, 175.0, 120.0], # REAL_3
		[121, 7.0, 190.0, 160.0], # REAL_4
	]:
		var p := PhysicsProps.new(data[1], data[2], 3)
		p.is_motor = true
		p.torque_output = data[3]
		_table[int(data[0])] = p

	# ── Ruedas ──────────────────────────────────────────────────────────────
	for t in [26, 31, 32, 33, 134, 49, 135, 114, 115, 185, 193, 313, 314, 315, 316]:
		var p := PhysicsProps.new(1.5, 90.0, 2)  # MECHANICS
		p.is_wheel = true
		_table[t] = p

	# ── Suspensiones ────────────────────────────────────────────────────────
	for t in [39, 76, 75, 96, 110, 106, 132, 130, 154, 294, 302, 298, 303]:
		var p := PhysicsProps.new(0.8, 100.0, 2)
		p.is_structure = true
		_table[t] = p

	# ── Frenos ──────────────────────────────────────────────────────────────
	for t in [235, 236, 237]:
		_table[t] = PhysicsProps.new(0.5, 80.0, 2)

	# ── Pistones ────────────────────────────────────────────────────────────
	for t in [92, 139, 140]:
		_table[t] = PhysicsProps.new(1.0, 100.0, 2)

	# ── Pesos ───────────────────────────────────────────────────────────────
	_table[117] = PhysicsProps.new(15.0,  200.0, 4)
	_table[118] = PhysicsProps.new(50.0,  300.0, 4)
	_table[105] = PhysicsProps.new(100.0, 400.0, 4)

	# ── Estructura básica ───────────────────────────────────────────────────
	for t in [9, 57, 13, 24, 40, 65, 66, 67, 68, 2, 10]:
		var p := PhysicsProps.new(0.5, 100.0, 0)  # BEAMS
		p.is_structure = true
		_table[t] = p

	# ── Armas ───────────────────────────────────────────────────────────────
	_table[90] = PhysicsProps.new(2.0, 80.0,  4)  # BOMB
	_table[89] = PhysicsProps.new(1.5, 80.0,  4)  # LASER
	_table[38] = PhysicsProps.new(3.0, 100.0, 4)  # MINIGUN

	# ── Asiento ─────────────────────────────────────────────────────────────
	_table[27] = PhysicsProps.new(1.0, 120.0, 0)

	# ── Planchas Aerodinámicas Modulares ───────────────────────────────────
	_table[350] = PhysicsProps.new(1.0, 80.0, 4)  # AERO_PLATE_1X1
	_table[351] = PhysicsProps.new(2.0, 80.0, 4)  # AERO_PLATE_1X2
	_table[352] = PhysicsProps.new(4.0, 80.0, 4)  # AERO_PLATE_2X2

	# ── Factorías y Minería Modular (Etapa 6) ───────────────────────────────
	var p_ext := PhysicsProps.new(2.5, 150.0, 4)  # PART_EXTRACTOR_DRILL
	p_ext.is_structure = true
	_table[360] = p_ext

	var p_conv := PhysicsProps.new(1.8, 120.0, 4)  # PART_CONVEYOR_BELT
	p_conv.is_structure = true
	_table[361] = p_conv

	var p_furn := PhysicsProps.new(3.5, 200.0, 4)  # PART_FURNACE
	p_furn.is_structure = true
	_table[362] = p_furn

	var p_press := PhysicsProps.new(4.0, 250.0, 4)  # PART_PRESS
	p_press.is_structure = true
	_table[363] = p_press

	var p_sell := PhysicsProps.new(2.0, 150.0, 4)  # PART_SELL_ZONE
	p_sell.is_structure = true
	_table[364] = p_sell

	var p_hopper := PhysicsProps.new(2.5, 180.0, 4)  # PART_STORAGE_HOPPER
	p_hopper.is_structure = true
	_table[365] = p_hopper

static func _make_gear(mass: float, radius: int) -> PhysicsProps:
	var p := PhysicsProps.new(mass, 100.0, 2)  # MECHANICS
	p.is_gear    = true
	p.gear_radius = radius
	# Límite de par admisible antes de rotura por cizallamiento (Nm)
	match radius:
		1: p.max_torque_limit = 50.0   # GEAR_8
		2: p.max_torque_limit = 90.0   # GEAR_16
		3: p.max_torque_limit = 140.0  # GEAR_24
		4: p.max_torque_limit = 200.0  # GEAR_32
		5: p.max_torque_limit = 280.0  # GEAR_40
		_: p.max_torque_limit = 50.0 * float(radius)
	return p

# ─── API pública ───────────────────────────────────────────────────────────
## Devuelve las propiedades de un tipo de pieza. Nunca retorna null.
static func get_props(part_type: int) -> PhysicsProps:
	_build_table()
	if _table.has(part_type):
		return _table[part_type]
	# Pieza desconocida — propiedades por defecto
	var fallback := PhysicsProps.new(1.0, 100.0, 255)
	fallback.is_structure = true
	return fallback

static func get_mass(part_type: int) -> float:
	return get_props(part_type).mass

static func is_wheel(part_type: int) -> bool:
	return get_props(part_type).is_wheel

static func is_motor(part_type: int) -> bool:
	return get_props(part_type).is_motor

static func is_gear(part_type: int) -> bool:
	return get_props(part_type).is_gear

static func is_axle(part_type: int) -> bool:
	return get_props(part_type).is_axle

static func is_structure(part_type: int) -> bool:
	return get_props(part_type).is_structure

static func is_weight(part_type: int) -> bool:
	return part_type == 117 or part_type == 118 or part_type == 105

static func is_aero_surface(part_type: int) -> bool:
	return part_type == 350 or part_type == 351 or part_type == 352 or part_type == 66 or part_type == 67 or part_type == 68

static func is_extractor(part_type: int) -> bool:
	return part_type == 360

static func is_conveyor(part_type: int) -> bool:
	return part_type == 361

static func is_furnace(part_type: int) -> bool:
	return part_type == 362

static func is_press(part_type: int) -> bool:
	return part_type == 363

static func is_sell_zone(part_type: int) -> bool:
	return part_type == 364

static func is_storage_hopper(part_type: int) -> bool:
	return part_type == 365

static func is_aerodynamically_dirty(part_type: int) -> bool:
	return is_wheel(part_type) or is_gear(part_type) or is_motor(part_type) or is_extractor(part_type) or is_furnace(part_type) or is_press(part_type) or is_sell_zone(part_type) or is_storage_hopper(part_type)

static func is_extensible(part_type: int) -> bool:
	## El extensor solo aplica a ejes y vigas estructurales; excluye ruedas, engranajes y máquinas.
	if is_extractor(part_type) or is_conveyor(part_type) or is_furnace(part_type) or is_press(part_type) or is_sell_zone(part_type) or is_storage_hopper(part_type):
		return false
	return is_axle(part_type) or is_structure(part_type)

static func get_gear_radius(part_type: int) -> int:
	return get_props(part_type).gear_radius

static func get_gear_max_torque(part_type: int) -> float:
	return get_props(part_type).max_torque_limit

## Longitud estándar en micro-voxeles del tipo de eje según Screw Drivers (1x2=2, 1x3=3, 1x4=4, 1x5=5, 1x7=7, etc.)
static func get_axle_length(part_type: int) -> int:
	match part_type:
		14: return 2   # AXIS_1X2
		15: return 3   # AXIS_1X3
		16: return 4   # AXIS_1X4
		17: return 5   # AXIS_1X5
		18: return 6   # AXIS_1X6
		19: return 7   # AXIS_1X7
		20: return 8   # AXIS_1X8
		138: return 9  # AXIS_1X9
		172: return 10 # AXIS_1X10
		_: return 3

## Número real de dientes del engranaje según Screw Drivers (PartGear8=8, PartGear24=24, PartGear40=40)
static func get_gear_teeth(part_type: int) -> int:
	match part_type:
		21: return 8    # PART_GEAR_8
		306: return 16  # PART_GEAR_16
		22: return 24   # PART_GEAR_24
		307: return 32  # PART_GEAR_32
		83: return 40   # PART_GEAR_40
		_: return maxi(8, get_gear_radius(part_type) * 8)

## Radio físico en metros según el tipo de rueda y su tamaño / longitud (S, M, L, XL)
## Admite tanto tipos discretos (26, 31, 32, 33...) como modificadores de tamaño en length_in_voxels (1..4 o escala en voxeles).
static func get_wheel_radius(part_type: int, length_in_voxels: int = 3) -> float:
	match length_in_voxels:
		1: return CELL_SIZE * 0.38   # Tamaño S ~0.19m
		2: return CELL_SIZE * 0.50   # Tamaño M ~0.25m
		3:
			# Si el part_type es explícitamente M, L o XL:
			match part_type:
				31, 49, 314:  return CELL_SIZE * 0.50   # M ~0.25m
				32, 135, 315: return CELL_SIZE * 0.70   # L ~0.35m
				33, 316:      return CELL_SIZE * 0.90   # XL ~0.45m
				_:            return CELL_SIZE * 0.70 if not (part_type in [26, 134, 313]) else CELL_SIZE * 0.38
		4: return CELL_SIZE * 0.90   # Tamaño XL ~0.45m
		5, 6: return CELL_SIZE * 0.70 # Tamaño L ~0.35m
		_:
			if length_in_voxels >= 7:
				return CELL_SIZE * 0.90 # Tamaño XL ~0.45m
			match part_type:
				26, 134, 313: return CELL_SIZE * 0.38   # Tamaño 1 (S) ~0.19m
				31, 49, 314:  return CELL_SIZE * 0.50   # Tamaño 2 (M) ~0.25m
				32, 135, 315: return CELL_SIZE * 0.70   # Tamaño 3 (L) ~0.35m
				33, 316:      return CELL_SIZE * 0.90   # Tamaño 4 (XL) ~0.45m
				_:            return CELL_SIZE * 0.50

## Compuesto de goma según el tipo de rueda (conectado con SurfaceMaterialDetector.TIRE_SURFACE_MULT)
static func get_wheel_compound(part_type: int) -> String:
	match part_type:
		313, 314, 315, 316: return "slick"
		134, 49, 135:       return "mud_terrain"
		_:                  return "street"

## Nombre legible para telemetría y HUD
static func get_part_name(part_type: int) -> String:
	match part_type:
		21: return "Piñón 8T"
		306: return "Engranaje 16T"
		22: return "Engranaje 24T"
		307: return "Engranaje 32T"
		83: return "Corona 40T"
		14, 15, 16, 17, 18, 19, 20, 138, 172: return "Eje de Transmisión"
		26: return "Rueda Street (S)"
		31: return "Rueda Street (M)"
		32: return "Rueda Street (L)"
		33: return "Rueda Street (XL)"
		134: return "Rueda Off-Road (S)"
		49: return "Rueda Off-Road (M)"
		135: return "Rueda Off-Road (L)"
		313: return "Rueda Racing (S)"
		314: return "Rueda Racing (M)"
		315: return "Rueda Racing (L)"
		316: return "Rueda Racing (XL)"
		9: return "Bloque Chasis 1x1"
		58: return "Motor Combustión 1"
		59: return "Motor Combustión 2"
		78: return "Motor Combustión 3"
		112: return "Motor Combustión 4"
		23: return "Motor Eléctrico 1"
		29: return "Motor Eléctrico 2"
		30: return "Motor Eléctrico 3"
		60: return "Motor Eléctrico 4"
		350: return "Plancha Aero 1x1"
		351: return "Plancha Aero 1x2"
		352: return "Plancha Aero 2x2"
		360: return "Extractor Minero"
		361: return "Cinta Transportadora"
		362: return "Horno de Fundición"
		363: return "Prensa Mecánica"
		364: return "Terminal de Venta"
		365: return "Tolva de Almacén"
		_: return "Pieza #%d" % part_type
