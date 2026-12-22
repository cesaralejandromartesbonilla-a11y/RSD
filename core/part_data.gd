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

	# ─── Bloques de fuerza (Wave 0 — Trailmakers parity) ────────────────────
	## Magnitud principal del bloque (N de empuje / N·m de par). 0.0 si la pieza
	## no es un bloque de fuerza.
	var force_output:  float = 0.0
	## Velocidad característica: para jets y hélices, la velocidad a la que el
	## empuje cae a la mitad. Para hover, la altura ideal de flotación (m).
	var curve_speed:   float = 0.0
	## Alcance/radio efectivo en metros (hover: largo del raycast).
	var effect_radius: float = 0.0
	## Huella de la pieza en BLOQUES de grid: (ancho_X, alto_Y, largo_Z).
	## El largo en Z lo sobrescribe `PartConfig.length_in_voxels` cuando es un
	## extensor o un eje. Por defecto 1x1x1 (un bloque estándar).
	var footprint: Vector3i = Vector3i(1, 1, 1)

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
	var p_chain := _make_gear(0.6, 2) # PART_GEAR_CHAIN (305)
	p_chain.max_torque_limit = 240.0
	_table[305] = p_chain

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

	# ── Motores de combustión y avanzados ───────────────────────────────────
	for data in [
		[58, 2.0, 150.0, 40.0],   # COMBUSTION_1
		[59, 3.0, 160.0, 70.0],   # COMBUSTION_2
		[78, 4.0, 175.0, 100.0],  # COMBUSTION_3
		[112, 5.5, 190.0, 140.0], # COMBUSTION_4
		[119, 3.5, 160.0, 80.0],  # REAL_2
		[120, 5.0, 175.0, 120.0], # REAL_3
		[121, 7.0, 190.0, 160.0], # REAL_4
		[189, 2.2, 140.0, 55.0],  # TWO_STROKE
		[201, 2.8, 155.0, 95.0],  # ROTARY_V1
		[202, 3.6, 165.0, 130.0], # ROTARY_V2
		[260, 6.5, 220.0, 185.0], # V_ENGINE
		[304, 7.5, 240.0, 210.0], # DUKE_ENGINE
		[312, 9.0, 280.0, 260.0], # FUSION_ENGINE
		[123, 1.5, 130.0, 45.0],  # PNEUMATIC_1
		[124, 2.2, 145.0, 75.0],  # PNEUMATIC_2
		[125, 3.0, 160.0, 110.0], # PNEUMATIC_3
	]:
		var p := PhysicsProps.new(data[1], data[2], 3)
		p.is_motor = true
		p.torque_output = data[3]
		_table[int(data[0])] = p

	# ── Ruedas y Orugas ─────────────────────────────────────────────────────
	for t in [26, 31, 32, 33, 134, 49, 135, 114, 115, 185, 193, 152, 313, 314, 315, 316]:
		var p := PhysicsProps.new(2.0 if t == 152 else 1.5, 180.0 if t == 152 else 90.0, 2)  # MECHANICS
		p.is_wheel = true
		_table[t] = p

	var p_track := PhysicsProps.new(3.2, 220.0, 2) # PART_TANK_TRACKS
	p_track.is_structure = true
	_table[310] = p_track
	var p_tsteer := PhysicsProps.new(1.5, 140.0, 2) # PART_TANK_STEERING_MODULE
	p_tsteer.is_structure = true
	_table[349] = p_tsteer

	# ── Suspensiones ────────────────────────────────────────────────────────
	for t in [39, 76, 75, 96, 110, 106, 132, 130, 154, 294, 302, 298, 303]:
		var p := PhysicsProps.new(0.8, 100.0, 2)
		p.is_structure = true
		_table[t] = p

	# ── Frenos ──────────────────────────────────────────────────────────────
	for t in [235, 236, 237]:
		var p_brk := PhysicsProps.new(0.5, 80.0, 2)
		p_brk.is_structure = true
		_table[t] = p_brk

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

	# ── Motores de Combustión Modulares por Partes (370..374) ───────────────
	var p_crank := PhysicsProps.new(2.4, 160.0, 3) # PART_ENGINE_CRANKCASE
	p_crank.is_structure = true
	_table[370] = p_crank
	var p_cyl := PhysicsProps.new(1.2, 140.0, 3)   # PART_ENGINE_CYLINDER
	p_cyl.is_structure = true
	_table[371] = p_cyl
	var p_head := PhysicsProps.new(0.9, 120.0, 3)  # PART_ENGINE_HEAD
	p_head.is_structure = true
	_table[372] = p_head
	_table[373] = PhysicsProps.new(0.7, 90.0, 3)   # PART_ENGINE_EXHAUST
	_table[374] = PhysicsProps.new(1.8, 150.0, 3)  # PART_ENGINE_FLYWHEEL

	var p_tank := PhysicsProps.new(1.4, 130.0, 4)  # PART_FLUID_TANK (SPECIALS)
	p_tank.is_structure = true
	_table[375] = p_tank

	var p_bridge := PhysicsProps.new(0.8, 100.0, 4) # PART_DATA_BRIDGE (SPECIALS)
	p_bridge.is_structure = true
	_table[376] = p_bridge

	var p_trophy := PhysicsProps.new(2.2, 160.0, 2) # PART_SUSPENSION_TROPHY (MECHANICS)
	_table[377] = p_trophy

	_build_force_blocks()

## ── Bloques de fuerza (Wave 0) ─────────────────────────────────────────────
## Todos son estructurales (aportan masa y volumen al chasis) y además
## declaran force_output / curve_speed / effect_radius. El comportamiento en
## runtime lo implementa cada ForceProvider de driving/blocks/*.
##
## `footprint` = (ancho_X, alto_Y, largo_Z) en BLOQUES de grid, donde cada
## bloque es una sección 3x3 de micro-voxeles con túnel pasante (igual que un
## bloque de chasis estándar, `PartData.SUBDIVISIONS` micro-voxeles por eje).
## `PartConfig.get_occupied_voxels()` lo expande; `(1,1,1)` es la huella
## estándar de todas las piezas 0..377 y NO debe cambiarse nunca.
static func _build_force_blocks() -> void:
	# T1 — Propulsión (380..384)
	var p_jet := PhysicsProps.new(2.0, 140.0, 4)         # PART_JET_ENGINE
	p_jet.is_structure = true
	p_jet.force_output = 2600.0
	p_jet.curve_speed = 55.0
	p_jet.footprint = Vector3i(1, 1, 3)                  # cuerpo alargado: 3 bloques de largo (tobera trasera)
	_table[380] = p_jet

	var p_gimbal := PhysicsProps.new(2.4, 150.0, 4)      # PART_JET_GIMBAL
	p_gimbal.is_structure = true
	p_gimbal.force_output = 2200.0
	p_gimbal.curve_speed = 50.0
	p_gimbal.footprint = Vector3i(2, 2, 2)               # carcasa 2x2 con anillo de vectorización
	_table[381] = p_gimbal

	var p_rocket := PhysicsProps.new(1.8, 120.0, 4)      # PART_ROCKET_ENGINE
	p_rocket.is_structure = true
	p_rocket.force_output = 4200.0
	p_rocket.curve_speed = 70.0
	p_rocket.footprint = Vector3i(1, 1, 3)               # cilindro largo 1x1x3
	_table[382] = p_rocket

	var p_prop := PhysicsProps.new(1.6, 130.0, 4)        # PART_PROP_BLOCK
	p_prop.is_structure = true
	p_prop.force_output = 1600.0
	p_prop.curve_speed = 35.0
	p_prop.footprint = Vector3i(1, 1, 2)                 # disco de hélice: 1 bloque de profundidad extra
	_table[383] = p_prop

	var p_thruster := PhysicsProps.new(0.6, 90.0, 4)     # PART_THRUSTER_SPACE
	p_thruster.is_structure = true
	p_thruster.force_output = 900.0
	p_thruster.curve_speed = 25.0
	p_thruster.footprint = Vector3i(1, 1, 1)             # tobera pequeña: bloque estándar
	_table[384] = p_thruster

	# T2 — Sustentación / flotación (385..387)
	var p_hover := PhysicsProps.new(2.2, 150.0, 4)       # PART_HOVER_BLOCK
	p_hover.is_structure = true
	p_hover.force_output = 9000.0                        # N máx a altura ideal
	p_hover.curve_speed = 0.9                            # altura ideal (m)
	p_hover.effect_radius = 1.6                          # largo del raycast (m)
	p_hover.footprint = Vector3i(2, 1, 2)                # plato ancho (cojín de aire), bajo
	_table[385] = p_hover

	var p_balloon := PhysicsProps.new(0.8, 80.0, 4)      # PART_AIR_BALLOON
	p_balloon.is_structure = true
	p_balloon.force_output = 420.0                       # N de empuje constante
	p_balloon.curve_speed = 0.0
	p_balloon.footprint = Vector3i(2, 2, 2)              # envoltura esférica (2x2x2 bloques)
	_table[386] = p_balloon

	var p_float := PhysicsProps.new(1.2, 110.0, 4)       # PART_BUOYANCY_FLOAT
	p_float.is_structure = true
	p_float.force_output = 550.0                         # N de empuje a plena inmersión
	p_float.effect_radius = 0.45                         # radio de volumen sumergido
	p_float.footprint = Vector3i(1, 1, 2)                # flotador compacto alargado
	_table[387] = p_float

	# Wave 2 — Agua (400..401)
	var p_pontoon := PhysicsProps.new(0.9, 95.0, 4)      # PART_PONTOON_1X1
	p_pontoon.is_structure = true
	p_pontoon.force_output = 650.0                       # N de empuje a plena inmersión
	p_pontoon.effect_radius = 0.45
	p_pontoon.footprint = Vector3i(1, 1, 1)              # pontón compacto 1x1
	_table[400] = p_pontoon

	var p_wturbine := PhysicsProps.new(2.0, 140.0, 3)    # PART_WATER_TURBINE
	p_wturbine.is_structure = true
	p_wturbine.force_output = 1200.0                     # N de empuje en el agua
	p_wturbine.effect_radius = 0.55
	p_wturbine.footprint = Vector3i(1, 1, 1)
	_table[401] = p_wturbine

	var p_outboard := PhysicsProps.new(2.6, 180.0, 3)    # PART_OUTBOARD_MOTOR
	p_outboard.is_structure = true
	p_outboard.force_output = 1350.0                     # N de empuje vectorizado en agua
	p_outboard.effect_radius = 0.65
	p_outboard.footprint = Vector3i(1, 2, 1)             # 2 bloques de alto
	_table[402] = p_outboard

	# T3 — Superficies aerodinámicas de control (388..390)
	var p_aileron := PhysicsProps.new(1.0, 90.0, 4)      # PART_AILERON
	p_aileron.is_structure = true
	p_aileron.force_output = 3200.0                      # N·m de par de alabeo
	p_aileron.footprint = Vector3i(2, 1, 3)              # ala ancha y fina
	_table[388] = p_aileron

	var p_fin := PhysicsProps.new(1.1, 90.0, 4)          # PART_WING_FIN
	p_fin.is_structure = true
	p_fin.force_output = 2800.0                          # N·m de par de guiñada
	p_fin.footprint = Vector3i(1, 3, 2)                  # deriva alta (3 bloques de alto)
	_table[389] = p_fin

	var p_spoiler := PhysicsProps.new(1.4, 100.0, 4)     # PART_SPOILER
	p_spoiler.is_structure = true
	p_spoiler.force_output = 1400.0                      # N de downforce base
	p_spoiler.footprint = Vector3i(2, 1, 2)              # plano de downforce bajo y ancho
	_table[390] = p_spoiler

	# T4 — Control y game feel (391..393)
	var p_gyro := PhysicsProps.new(1.8, 140.0, 4)        # PART_GYRO_STABILIZER
	p_gyro.is_structure = true
	p_gyro.force_output = 3.2                            # rigidez de enderezado
	p_gyro.curve_speed = 1.8                             # amortiguación
	p_gyro.footprint = Vector3i(2, 2, 2)                 # masa de giroscopio compacta y cúbica
	_table[391] = p_gyro

	var p_airctl := PhysicsProps.new(0.9, 100.0, 4)      # PART_AIR_CONTROL
	p_airctl.is_structure = true
	p_airctl.force_output = 950.0                        # N·m de par aéreo
	p_airctl.footprint = Vector3i(1, 1, 1)               # bloque estándar
	_table[392] = p_airctl

	var p_squeezer := PhysicsProps.new(0.5, 80.0, 4)     # PART_STEER_SQUEEZER
	p_squeezer.is_structure = true
	p_squeezer.force_output = 0.55                       # fracción mínima de ángulo
	p_squeezer.curve_speed = 22.0                        # m/s a la que empieza a recortar
	p_squeezer.footprint = Vector3i(1, 1, 1)             # bloque estándar
	_table[393] = p_squeezer

	# T5 — Lógica y sensores (394..399) — sin efecto físico propio
	for t in [394, 395, 396, 397, 398, 399]:
		var p_logic := PhysicsProps.new(0.4, 60.0, 4)
		p_logic.is_structure = true
		p_logic.footprint = Vector3i(1, 1, 1)            # sensores/lógica: bloque estándar
		_table[t] = p_logic

## Huella de una pieza en BLOQUES de grid: (ancho_X, alto_Y, largo_Z).
## `(1,1,1)` = un bloque estándar 3x3 micro-voxeles con túnel (default de 0..377).
static func get_footprint(part_type: int) -> Vector3i:
	return get_props(part_type).footprint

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
		152, 193, 310:      return "track"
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
		189: return "Motor 2 Tiempos"
		201: return "Motor Rotativo V1"
		202: return "Motor Rotativo V2"
		260: return "Motor V-Engine"
		304: return "Motor Duke"
		312: return "Motor Fusión"
		123: return "Motor Neumático 1"
		124: return "Motor Neumático 2"
		125: return "Motor Neumático 3"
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
		370: return "Base Cárter / Cigüeñal"
		371: return "Bloque Cilindro"
		372: return "Culata / Cubierta"
		373: return "Colector de Escape"
		374: return "Volante de Inercia"
		305: return "Piñón de Cadena"
		92:  return "Pistón Hidráulico 1"
		139: return "Pistón Hidráulico 2"
		140: return "Pistón Hidráulico 3"
		152: return "Rueda de Oruga"
		193: return "Rueda Tractor"
		310: return "Oruga de Tanque"
		349: return "Módulo Giro Tanque"
		375: return "Tanque Fluido Modular"
		376: return "Conector de Datos (Bus)"
		377: return "Suspensión Trophy (Trailing Arm)"
		_: return "Pieza #%d" % part_type

static func is_fluid_tank(part_type: int) -> bool:
	return part_type == 375

static func is_data_bridge(part_type: int) -> bool:
	return part_type == 376

static func is_suspension(part_type: int) -> bool:
	return part_type in [39, 76, 75, 96, 110, 106, 132, 130, 154, 294, 302, 298, 303, 377]

static func get_suspension_specs(part_type: int) -> Dictionary:
	if part_type == 377:
		return { "travel": 0.24, "stiffness": 1800.0, "damping": 180.0 }
	return { "travel": 0.14, "stiffness": 2200.0, "damping": 160.0 }

static func is_brake(part_type: int) -> bool:
	return part_type in [235, 236, 237]

static func get_brake_torque(part_type: int) -> float:
	match part_type:
		235: return 900.0
		236: return 1400.0
		237: return 2000.0
	return 0.0

static func is_piston(part_type: int) -> bool:
	return part_type in [92, 139, 140]

static func get_piston_specs(part_type: int) -> Dictionary:
	match part_type:
		139: return { "force": 3200.0, "stroke": 0.50, "speed": 1.4 }
		140: return { "force": 5000.0, "stroke": 0.65, "speed": 1.8 }
		_:   return { "force": 1800.0, "stroke": 0.40, "speed": 1.1 }

static func is_seat(part_type: int) -> bool:
	return part_type == 27

static func is_chain_sprocket(part_type: int) -> bool:
	return part_type == 305

static func is_tank_track_part(part_type: int) -> bool:
	return part_type == 310 or part_type == 152 or part_type == 349

static func is_modular_engine_part(part_type: int) -> bool:
	return part_type >= 370 and part_type <= 374

## Curva de par normalizada (0..1 RPM -> 0..1 Torque) según familia de motor.
static func get_motor_curve(motor_family: int) -> Curve:
	var c := Curve.new()
	match motor_family:
		1: # ELECTRIC: par instantáneo alto desde 0 RPM y meseta sostenida
			c.add_point(Vector2(0.00, 0.88))
			c.add_point(Vector2(0.25, 1.00))
			c.add_point(Vector2(0.55, 0.98))
			c.add_point(Vector2(0.80, 0.88))
			c.add_point(Vector2(1.00, 0.72))
		3: # V_ENGINE: alto par sostenido en medio y alto régimen
			c.add_point(Vector2(0.00, 0.72))
			c.add_point(Vector2(0.45, 1.00))
			c.add_point(Vector2(0.80, 0.96))
			c.add_point(Vector2(1.00, 0.84))
		4: # ROTARY: entrega progresiva hacia altas RPM
			c.add_point(Vector2(0.00, 0.42))
			c.add_point(Vector2(0.50, 0.78))
			c.add_point(Vector2(0.85, 1.00))
			c.add_point(Vector2(1.00, 0.95))
		5: # PNEUMATIC: empuje inicial fuerte por presión acumulada
			c.add_point(Vector2(0.00, 0.96))
			c.add_point(Vector2(0.45, 0.85))
			c.add_point(Vector2(1.00, 0.62))
		_: # COMBUSTION: pico en medio/alto régimen
			c.add_point(Vector2(0.00, 0.55))
			c.add_point(Vector2(0.50, 0.95))
			c.add_point(Vector2(0.68, 1.00))
			c.add_point(Vector2(1.00, 0.78))
	c.bake()
	return c

## Tasa de respuesta de RPM (inercia inversa) por familia de motor.
static func get_motor_inertia_rate(motor_family: int) -> float:
	match motor_family:
		1: return 10.0 # ELECTRIC: respuesta casi instantánea
		3: return 4.8  # V_ENGINE: mayor masa rotacional
		4: return 8.5  # ROTARY: sube rápido de vueltas
		5: return 7.5  # PNEUMATIC
		_: return 6.0  # COMBUSTION
