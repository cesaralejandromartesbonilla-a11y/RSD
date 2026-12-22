## part_enums.gd
## Enumeraciones base del sistema de piezas.
## Traducidas directamente del código fuente de Screw Drivers (PartType, PartDirection,
## PartRotation, PartCategory, JointType) via ingeniería inversa con ILSpy.

# ─── Dirección de la pieza en el espacio 3D ────────────────────────────────
enum PartDirection {
	NORTH = 0,
	EAST  = 1,
	SOUTH = 2,
	WEST  = 3,
	UP    = 4,
	DOWN  = 5,
}

# ─── Rotación sobre el propio eje de la pieza ──────────────────────────────
enum PartRotation {
	UP    = 0,
	RIGHT = 1,
	DOWN  = 2,
	LEFT  = 3,
}

# ─── Tipo de joint físico ──────────────────────────────────────────────────
enum JointType {
	FIXED  = 0,
	HINGE  = 1,
	PISTON = 2,
}

# ─── Categorías del catálogo (UI / filtros) ────────────────────────────────
enum PartCategory {
	BEAMS      = 0,
	CONNECTORS = 1,
	MECHANICS  = 2,
	ENGINES    = 3,
	SPECIALS   = 4,
	VISUALS    = 5,
	PRETTY_FLY = 6,
	BLUEPRINTS = 7,
	NONE       = 255,
}

# ─── Todos los tipos de pieza ──────────────────────────────────────────────
# Valores numéricos respetan los IDs originales de Screw Drivers para compatibilidad
# con blueprints exportados desde el juego de referencia.
enum PartType {
	NONE = 0,

	# Pines / conectores básicos
	PART_PIN_ROUND_2X1 = 2,
	PART_PIN_ROUND_3X1 = 10,

	# Ejes (Axis)
	PART_AXIS_1X2  = 14,
	PART_AXIS_1X3  = 15,
	PART_AXIS_1X4  = 16,
	PART_AXIS_1X5  = 17,
	PART_AXIS_1X6  = 18,
	PART_AXIS_1X7  = 19,
	PART_AXIS_1X8  = 20,
	PART_AXIS_1X9  = 138,
	PART_AXIS_1X10 = 172,

	# Engranajes (Gears) — tamaños originales de Screw Drivers
	PART_GEAR_8  = 21,   # radio ~1 grid unit
	PART_GEAR_16 = 306,  # radio ~2
	PART_GEAR_24 = 22,   # radio ~3
	PART_GEAR_32 = 307,  # radio ~4
	PART_GEAR_40 = 83,   # radio ~5

	# Engranajes especiales
	PART_GEAR_CORNER_1X1   = 173,
	PART_GEAR_CORNER_4     = 28,
	PART_GEAR_PLANET       = 151,
	PART_GEAR_PLATE        = 174,
	PART_GEAR_WORM_1X3     = 175,
	PART_GEAR_CHAIN        = 305,
	PART_GEAR_HOLDER_STATIC  = 309,
	PART_GEAR_HOLDER_DYNAMIC = 308,

	# Transmisiones
	PART_GEAR_TRANSMISSION_2        = 101,
	PART_GEAR_TRANSMISSION_3        = 102,
	PART_GEAR_TRANSMISSION_SPRING_2 = 230,
	PART_GEAR_TRANSMISSION_SPRING_3 = 231,
	PART_CLUTCH      = 342,
	PART_DIFFERENTIAL = 343,

	# Motores eléctricos
	PART_MOTOR_ELECTRO_1        = 23,
	PART_MOTOR_ELECTRO_2        = 29,
	PART_MOTOR_ELECTRO_3        = 30,
	PART_MOTOR_ELECTRO_4        = 60,
	PART_MOTOR_ELECTRO_5        = 61,
	PART_MOTOR_ELECTRO_6        = 62,
	PART_MOTOR_ELECTRO_7        = 63,
	PART_MOTOR_ELECTRO_8        = 64,
	PART_MOTOR_ELECTRO_SMALL_1  = 81,
	PART_MOTOR_ELECTRO_SMALL_2  = 113,
	PART_MOTOR_ELECTRO_AC_1     = 195,
	PART_MOTOR_ELECTRO_AC_2     = 196,

	# Motores de combustión
	PART_MOTOR_COMBUSTION_1      = 58,
	PART_MOTOR_COMBUSTION_2      = 59,
	PART_MOTOR_COMBUSTION_3      = 78,
	PART_MOTOR_COMBUSTION_4      = 112,
	PART_MOTOR_COMBUSTION_REAL_2 = 119,
	PART_MOTOR_COMBUSTION_REAL_3 = 120,
	PART_MOTOR_COMBUSTION_REAL_4 = 121,
	PART_MOTOR_TWO_STROKE        = 189,
	PART_MOTOR_ROTARY_V1         = 201,
	PART_MOTOR_ROTARY_V2         = 202,
	PART_MOTOR_V_ENGINE          = 260,
	PART_MOTOR_DUKE_ENGINE       = 304,
	PART_MOTOR_FUSION_ENGINE     = 312,

	# Motores especiales
	PART_MOTOR_PNEUMATIC_1  = 123,
	PART_MOTOR_PNEUMATIC_2  = 124,
	PART_MOTOR_PNEUMATIC_3  = 125,
	PART_MOTOR_HAMSTERWHEEL = 244,

	# Suspensiones
	PART_SUSPENSION_1X1         = 39,
	PART_SUSPENSION_1X1_MID     = 76,
	PART_SUSPENSION_1X1_STIFF   = 75,
	PART_SUSPENSION_3X1         = 96,
	PART_SUSPENSION_DIRT_SMALL  = 110,
	PART_SUSPENSION_DIRT_BIG    = 106,
	PART_SUSPENSION_STREET_SMALL = 132,
	PART_SUSPENSION_STREET_BIG   = 130,
	PART_SUSPENSION_MOTORCYCLE   = 154,
	PART_SUSPENSION_SMALL        = 294,
	PART_SUSPENSION_RACE_1       = 302,
	PART_SUSPENSION_RACE_2       = 298,
	PART_SUSPENSION_RACE_3       = 303,

	# Ruedas
	PART_WHEEL_STREET_1  = 26,
	PART_WHEEL_STREET_2  = 31,
	PART_WHEEL_STREET_3  = 32,
	PART_WHEEL_STREET_4  = 33,
	PART_WHEEL_DIRT_1    = 134,
	PART_WHEEL_DIRT_2    = 49,
	PART_WHEEL_DIRT_3    = 135,
	PART_WHEEL_BICYCLE   = 114,
	PART_WHEEL_CARRIAGE  = 115,
	PART_WHEEL_GO_KART_1 = 185,
	PART_WHEEL_TRACTOR   = 193,
	PART_WHEEL_NEW_1     = 313,
	PART_WHEEL_NEW_2     = 314,
	PART_WHEEL_NEW_3     = 315,
	PART_WHEEL_NEW_4     = 316,

	# Oruga (tank tracks)
	PART_TANK_TRACKS         = 310,
	PART_TANK_TRACK_WHEEL    = 152,
	PART_TANK_STEERING_MODULE = 349,

	# Pistones / bisagras
	PART_PISTON_1 = 92,
	PART_PISTON_2 = 139,
	PART_PISTON_3 = 140,

	# Frenos
	PART_BRAKE_1 = 235,
	PART_BRAKE_2 = 236,
	PART_BRAKE_3 = 237,

	# Estructura — vigas y bloques básicos (MVP)
	PART_TURN_1X1X2     = 9,
	PART_TURN_1X1X3     = 57,
	PART_TURN_1X3X3     = 13,
	PART_CROSS_EXTEND   = 24,
	PART_M_CROSS_1X1X2  = 40,
	PART_BEAM_7         = 65,
	PART_BEAM_45X2      = 66,
	PART_BEAM_45X3      = 67,
	PART_BEAM_45X4      = 68,

	# Pesos
	PART_WEIGHT_15  = 117,
	PART_WEIGHT_50  = 118,
	PART_WEIGHT_100 = 105,

	# Nitro
	PART_NITRO       = 44,
	PART_NITRO_SMALL = 214,

	# Armas
	PART_WEAPON_BOMB    = 90,
	PART_WEAPON_LASER   = 89,
	PART_WEAPON_MINIGUN = 38,

	# Asiento
	PART_SEAT = 27,

	# Superficies Aerodinámicas Modulares (Planchas multipropósito: Alerón, Difusor, Suelo, Deriva)
	PART_AERO_PLATE_1X1 = 350,
	PART_AERO_PLATE_1X2 = 351,
	PART_AERO_PLATE_2X2 = 352,

	# Factorías & Logística Modular (Etapa 6)
	PART_EXTRACTOR_DRILL = 360,
	PART_CONVEYOR_BELT   = 361,
	PART_FURNACE         = 362,
	PART_PRESS           = 363,
	PART_SELL_ZONE       = 364,
	PART_STORAGE_HOPPER  = 365,

	# Motores de Combustión Modulares por Partes
	PART_ENGINE_CRANKCASE = 370,
	PART_ENGINE_CYLINDER  = 371,
	PART_ENGINE_HEAD      = 372,
	PART_ENGINE_EXHAUST   = 373,
	PART_ENGINE_FLYWHEEL  = 374,
	PART_FLUID_TANK       = 375,
	PART_DATA_BRIDGE      = 376,
	PART_SUSPENSION_TROPHY = 377,

	# ─── Bloques de fuerza (Trailmakers parity — Wave 0) ────────────────────
	# Rango reservado 380..399 para los tracks paralelos. Cada bloque declara
	# aquí su ID y su propietario; los tracks NO editan este archivo.
	#
	#   T1 Propulsión  380..384
	#   T2 Sustentación 385..387
	#   T3 Aero        388..390
	#   T4 Control     391..393
	#   T5 Lógica      394..399

	# T1 — Propulsión
	PART_JET_ENGINE      = 380,  # Empuje directo en +eje local
	PART_JET_GIMBAL      = 381,  # Empuje cartesiano 2 ejes (controlable por input)
	PART_ROCKET_ENGINE   = 382,  # Empuje con curva de combustión corta
	PART_PROP_BLOCK      = 383,  # Hélice: empuje axial proporcional a RPM
	PART_THRUSTER_SPACE  = 384,  # Thruster de maniobra, empuje bajo continuo

	# T2 — Sustentación / flotación
	PART_HOVER_BLOCK     = 385,  # Fuerza vertical por raycast al suelo
	PART_AIR_BALLOON     = 386,  # Empuje vertical constante (dirigible)
	PART_BUOYANCY_FLOAT  = 387,  # Flotabilidad por volumen sumergido

	# T3 — Superficies aerodinámicas de control
	PART_AILERON         = 388,  # Alerón: par de alabeo
	PART_WING_FIN        = 389,  # Deriva/estabilizador: par de guiñada
	PART_SPOILER         = 390,  # Spoiler: downforce + drag aumentado

	# T4 — Control y game feel
	PART_GYRO_STABILIZER = 391,  # Auto-enderezado como bloque
	PART_AIR_CONTROL     = 392,  # Par aéreo en Yaw/Pitch como bloque
	PART_STEER_SQUEEZER  = 393,  # Asistencia de dirección a alta velocidad

	# T5 — Lógica y sensores
	PART_SENSOR_SPEED    = 394,
	PART_SENSOR_ANGLE    = 395,
	PART_SENSOR_ALTITUDE = 396,
	PART_LOGIC_AND       = 397,
	PART_LOGIC_OR        = 398,
	PART_LOGIC_NOT       = 399,

	# Wave 2 — Agua (Pontón 1×1 y Turbina de Agua)
	PART_PONTOON_1X1     = 400,  # Pontón compacto 1×1 amarillo con esquinas grises
	PART_WATER_TURBINE   = 401,  # Turbina de agua amarilla (empuje sólo sumergida)
	PART_OUTBOARD_MOTOR  = 402,  # Motor fuera de borda 2 bloques alto con giro vectorizado
}
