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
	_add(9,  "⬛ Bloque Básico 1x1", 0)  # BEAMS — cubo estructural
	_add(65, "🪵 Viga Beam 7",      0)
	_add(66, "📐 Viga 45°x2 (Aero)", 0)
	_add(67, "📐 Viga 45°x3 (Aero)", 0)
	_add(68, "📐 Viga 45°x4 (Aero)", 0)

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
	_add(39, "📐 Suspensión 1x1",       2)
	_add(76, "📐 Suspensión Media",     2)
	_add(235, "🛑 Freno Disco 1",       2)

	# ── Motores ─────────────────────────────────────────────────────────────
	_add(23, "⚡ Motor Electro 1",       3)  # ENGINES — 40 Nm
	_add(29, "⚡ Motor Electro 2",       3)  # 70 Nm
	_add(30, "⚡ Motor Electro 3",       3)  # 110 Nm

	# ── Especiales: Aerodinámica y Cargas (SPECIALS = 4) ────────────────────
	_add(350, "🌬️ Plancha Aero 1x1", 4)  # SPECIALS
	_add(351, "🌬️ Plancha Aero 1x2", 4)
	_add(352, "🌬️ Plancha Aero 2x2", 4)
	_add(117, "⚖️ Lastre 15kg",         4)
	_add(118, "⚖️ Lastre 50kg",         4)
	_add(105, "⚖️ Lastre 100kg",        4)
	_add(27,  "💺 Asiento Cabina",       4)

	# ── Factorías y Minería Modular (FACTORIES = 5) ────────────────────────
	_add(360, "⛏️ Extractor Minero",    5)
	_add(361, "📦 Cinta Transportadora", 5)
	_add(362, "🔥 Horno de Fundición",   5)
	_add(363, "🔨 Prensa Mecánica",      5)
	_add(364, "💰 Terminal de Venta",    5)
	_add(365, "📥 Tolva de Almacén",     5)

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
