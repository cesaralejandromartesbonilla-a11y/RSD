## part_registry.gd  [Autoload: PartRegistry]
## Catálogo de piezas disponibles para el jugador.
## Sabe qué piezas existen, qué categoría tienen y cómo mostrarlas en el UI.

extends Node

# ─── Estructura de entrada del catálogo ────────────────────────────────────
class CatalogEntry:
	var part_type:  int     ## PartType
	var display_name: String
	var category:   int     ## PartCategory
	var unlocked:   bool = true  ## en MVP todo está desbloqueado
	var mesh_id:    String = ""  ## nombre del recurso 3D (se llena cuando haya arte)

	func _init(t: int, name: String, cat: int) -> void:
		part_type    = t
		display_name = name
		category     = cat

# ─── Catálogo MVP ──────────────────────────────────────────────────────────
## Solo se incluyen los tipos que vamos a implementar en el MVP.
## Se amplía sin tocar este autoload: llamar a register_part().
var _catalog: Array[CatalogEntry] = []
var _by_type: Dictionary = {}    # int → CatalogEntry
var _by_cat:  Dictionary = {}    # int → Array[CatalogEntry]

func _ready() -> void:
	_register_mvp_parts()

func _register_mvp_parts() -> void:
	# ── Estructura (Vigas / Bloques) ────────────────────────────────────────
	_add(9,  "⬛ Bloque Básico 1x1", 0)  # BEAMS — extensible con Extensor

	# ── Conectores y Ejes ───────────────────────────────────────────────────
	_add(14, "🔗 Eje Axis 1x2 (2 Vox)", 1)  # CONNECTORS
	_add(15, "🔗 Eje Axis 1x3 (3 Vox)", 1)
	_add(16, "🔗 Eje Axis 1x4 (4 Vox)", 1)
	_add(17, "🔗 Eje Axis 1x5 (5 Vox)", 1)
	_add(19, "🔗 Eje Axis 1x7 (7 Vox)", 1)
	_add(20, "🔗 Eje Axis 1x8 (8 Vox)", 1)
	_add(2,  "📌 Pasador Pin 2x1",      1)
	_add(10, "📌 Pasador Pin 3x1",      1)

	# ── Mecánica: Engranajes (Gears con tamaños de Screw Drivers) ───────────
	_add(21,  "⚙️ Gear 8 (8 Dientes)",   2)  # MECHANICS — radio 0.5 (1x1)
	_add(22,  "⚙️ Gear 24 (24 Dientes)", 2)  # radio 1.5 (3x3)
	_add(83,  "⚙️ Gear 40 (40 Dientes)", 2)  # radio 2.5 (5x5)
	_add(305, "⛓️ Cadena Gear Chain",   2)

	# ── Mecánica: Ruedas y Suspensiones ─────────────────────────────────────
	_add(26, "🔵 Rueda Calle (Street)", 2)
	_add(49, "🟫 Rueda Todoterreno",    2)
	_add(31, "🔘 Rueda Street 2",       2)
	_add(39,  "📐 Suspensión 1x1",            2)
	_add(76,  "📐 Suspensión Media",          2)
	_add(377, "🏜️ Suspensión Trophy",         2)
	_add(235, "🛑 Freno Disco 1 (900 Nm)",    2)
	_add(236, "🛑 Freno Disco 2 (1400 Nm)",   2)
	_add(237, "🛑 Freno Disco 3 (2000 Nm)",   2)
	_add(92,  "🔩 Pistón Hidráulico 1",       2)
	_add(139, "🔩 Pistón Hidráulico 2",       2)
	_add(140, "🔩 Pistón Hidráulico 3",       2)
	_add(193, "🚜 Rueda Tractor",             2)
	_add(152, "⚙️ Rueda de Oruga",            2)

	# ── Motores ─────────────────────────────────────────────────────────────
	_add(23,  "⚡ Motor Electro 1",         3)  # ENGINES — 20 Nm
	_add(29,  "⚡ Motor Electro 2",         3)  # 35 Nm
	_add(30,  "⚡ Motor Electro 3",         3)  # 55 Nm
	_add(58,  "🔥 Motor Combustión 1",      3)  # 40 Nm
	_add(260, "🔥 Motor V-Engine",          3)  # 185 Nm
	_add(304, "🔥 Motor Duke",              3)  # 210 Nm
	_add(201, "🌀 Motor Rotativo V1",       3)  # 95 Nm
	_add(123, "💨 Motor Neumático 1",       3)  # 45 Nm

	# ── Motores de Combustión Modulares por Partes (370..374) ───────────────
	_add(370, "🔩 Base Cárter / Cigüeñal",  3)
	_add(371, "🧱 Bloque Cilindro",         3)
	_add(372, "🔺 Culata / Cubierta",       3)
	_add(373, "💨 Colector de Escape",      3)
	_add(374, "⚙️ Volante de Inercia",      3)

	# ── Especiales: Aerodinámica y Fluidos (SPECIALS = 4) ───────────────────
	_add(350, "🌬️ Plancha Aero 1x1",       4)  # SPECIALS
	_add(351, "🌬️ Plancha Aero 1x2",       4)
	_add(352, "🌬️ Plancha Aero 2x2",       4)
	_add(27,  "💺 Asiento Cabina",          4)
	_add(375, "💧 Tanque Fluido Modular",   4)
	_add(376, "📡 Conector de Datos (Bus)", 4)

	# ── Factorías y Minería Modular (FACTORIES = 5) ────────────────────────
	_add(360, "⛏️ Extractor Minero",    5)
	_add(361, "📦 Cinta Transportadora", 5)
	_add(362, "🔥 Horno de Fundición",   5)
	_add(363, "🔨 Prensa Mecánica",      5)
	_add(364, "💰 Terminal de Venta",    5)
	_add(365, "📥 Tolva de Almacén",     5)

	# ── Bloques de Fuerza (Wave 1) ──────────────────────────────────────────
	# Motores de reacción y superficies: comparten la categoría ENGINES (3)
	# porque el jugador los busca junto a la propulsión.
	_add(380, "🛩️ Jet Engine",           3)
	_add(381, "🛩️ Jet Gimbal",           3)
	_add(382, "🚀 Cohete",               3)
	_add(383, "🌀 Hélice",               3)
	_add(384, "✨ Thruster Espacial",    3)

	# Sustentación, aero y control: SPECIALS (4), junto a las planchas aero.
	_add(385, "🛸 Bloque Hover",         4)
	_add(386, "🎈 Globo Aerostático",    4)
	_add(387, "🫧 Flotador",             4)
	_add(388, "🪽 Alerón",               4)
	_add(389, "🪁 Deriva / Estabilizador", 4)
	_add(390, "🪂 Spoiler",              4)
	_add(391, "🧭 Giroscopio Estabilizador", 4)
	_add(392, "🎮 Control Aéreo",        4)
	_add(393, "🎯 Asistencia de Dirección", 4)

	# Sensores y lógica: SPECIALS (4) hasta que exista una categoría propia.
	_add(394, "📊 Sensor de Velocidad",  4)
	_add(395, "📐 Sensor de Ángulo",     4)
	_add(396, "📏 Sensor de Altitud",    4)
	_add(397, "🔲 Lógica AND",           4)
	_add(398, "🔳 Lógica OR",            4)
	_add(399, "🚫 Lógica NOT",           4)

	# Wave 2 — Agua
	_add(400, "🟡 Pontón 1×1",           4)
	_add(401, "🚤 Turbina de Agua",      3)
	_add(402, "⚓ Motor Fuera de Borda", 3)

# ─── API pública ───────────────────────────────────────────────────────────
func register_part(entry: CatalogEntry) -> void:
	_catalog.append(entry)
	_by_type[entry.part_type] = entry
	if not _by_cat.has(entry.category):
		_by_cat[entry.category] = []
	_by_cat[entry.category].append(entry)

func get_entry(part_type: int) -> CatalogEntry:
	return _by_type.get(part_type, null)

func get_display_name(part_type: int) -> String:
	var e := get_entry(part_type)
	return e.display_name if e else "Pieza %d" % part_type

func get_all_unlocked() -> Array[CatalogEntry]:
	return _catalog.filter(func(e): return e.unlocked)

func get_by_category(cat: int) -> Array:
	return _by_cat.get(cat, [])

# ─── Interno ───────────────────────────────────────────────────────────────
func _add(t: int, display_name: String, cat: int) -> void:
	var e := CatalogEntry.new(t, display_name, cat)
	register_part(e)
