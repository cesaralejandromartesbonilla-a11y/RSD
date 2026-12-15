## hud_build.gd
## HUD inferior para RSD: Barra de herramientas (Hotbar 1..8), telemetría de tren motriz
## en tiempo real, velocímetro, tacómetro de RPM y feedback de conducción.

class_name HudBuild
extends CanvasLayer

const PartData = preload("res://core/part_data.gd")
const PartRegistryScript = preload("res://core/part_registry.gd")

signal hotbar_selected(part_type: int)
signal open_save_requested()
signal open_load_requested()
signal open_catalog_requested()
signal submode_selected(mode: int)
signal undo_requested()
signal redo_requested()
signal wind_tunnel_toggled()
signal hotbar_mode_toggled()
signal mirror_toggled()
signal rotate_requested()
signal focus_requested()
signal tool_slot_selected(idx: int)
signal vehicle_checks_requested()
signal shortcuts_requested()

# ─── Colores por categoría (iguales que en build_mode y catalog) ───────────────
const CAT_COLORS: Dictionary = {
	0: Color(0.35, 0.55, 0.90),
	1: Color(0.40, 0.80, 0.50),
	2: Color(0.90, 0.75, 0.15),
	3: Color(0.95, 0.42, 0.12),
	4: Color(0.75, 0.30, 0.80),
	255: Color(0.55, 0.55, 0.60),
}
const DIR_NAMES: Array[String] = ["NORTH →", "EAST →", "SOUTH ←", "WEST ←", "UP ↑", "DOWN ↓"]

# Hotbar piezas rápidas (Modo 0: Piezas)
const HOTBAR_CONFIG: Array[Dictionary] = [
	{ "key": "1", "type": 9,   "label": "⬛ Bloque" },
	{ "key": "2", "type": 23,  "label": "⚡ Motor" },
	{ "key": "3", "type": 21,  "label": "⚙️ 8T" },
	{ "key": "4", "type": 22,  "label": "⚙️ 24T" },
	{ "key": "5", "type": 83,  "label": "⚙️ 40T" },
	{ "key": "6", "type": 15,  "label": "🔗 Eje" },
	{ "key": "7", "type": 26,  "label": "🔵 rueda" },
]

# Hotbar herramientas de edición (Modo 1: Herramientas)
const TOOLS_CONFIG: Array[Dictionary] = [
	{ "key": "1", "action": 0, "label": "🔨 Construir",       "color": Color(0.20, 0.45, 0.85) },
	{ "key": "2", "action": 1, "label": "📐 Moldear",         "color": Color(0.15, 0.70, 0.35) },
	{ "key": "3", "action": 3, "label": "🔗 Enlazar / Config","color": Color(0.15, 0.75, 0.85) },
	{ "key": "4", "action": 5, "label": "🔬 Inspección",      "color": Color(0.45, 0.65, 0.90) },
]

# ─── Nodos internos ────────────────────────────────────────────────────────────
var _bar_root: Control
var _top_right_bar: HBoxContainer
var _selected_piece_btn: Button
var _recent_parts_panel: PanelContainer
var _recent_parts_grid: GridContainer
var _recent_parts: Array[int] = [1]
var _link_tools_panel: PanelContainer
var _link_tool_buttons: Dictionary = {}
var _mold_tools_panel: PanelContainer
var _mold_tool_buttons: Dictionary = {}
var _mold_mirror_btn: Button
var _inspect_tools_panel: PanelContainer
var _inspect_bar_open: bool = false
var _drive_telemetry_panel: PanelContainer
var _slider_wrapper: Control
var _slider_content: VBoxContainer
var _hotbar_container: HBoxContainer
var _tools_container: HBoxContainer
var _hotbar_buttons: Array[Button] = []
var _tool_buttons: Array[Button] = []
var _mode_toggle_btn: Button
var _mirror_status_label: Label
var _current_hotbar_mode: int = 0
var _hotbar_tween: Tween = null

var _piece_color_rect: ColorRect
var _part_registry_inst = null

func _get_part_registry():
	if _part_registry_inst != null:
		return _part_registry_inst
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and tree.root.has_node("PartRegistry"):
		_part_registry_inst = tree.root.get_node("PartRegistry")
		return _part_registry_inst
	_part_registry_inst = PartRegistryScript.new()
	return _part_registry_inst
var _piece_name_label: Label
var _piece_cat_label:  Label
var _rot_label:        Label
var _powertrain_label: Label
var _info_label:       Label

# Drive mode widgets
var _drive_container: HBoxContainer
var _speed_label:     Label
var _rpm_bar_label:   Label
var _drive_info_label: Label

var _current_mode_is_drive: bool = false
var _active_hotbar_idx: int = -1
var _submode_buttons: Array[Button] = []
var _current_submode: int = 0

# ─── Init ──────────────────────────────────────────────────────────────────────
func _ready() -> void:
	layer = 5
	_build_ui()

# ─── Construcción del UI ───────────────────────────────────────────────────────
func _build_ui() -> void:
	# Inicialización defensiva de labels de compatibilidad
	_mirror_status_label = Label.new()
	_piece_name_label = Label.new()
	_piece_cat_label = Label.new()
	_powertrain_label = Label.new()

	_bar_root = Control.new()
	_bar_root.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar_root.custom_minimum_size = Vector2(0, 46)
	_bar_root.offset_top    = -46.0
	_bar_root.offset_bottom = 0.0
	_bar_root.focus_mode = Control.FOCUS_NONE
	add_child(_bar_root)

	# Fondo semitransparente con borde superior sutil
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.10, 0.90)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar_root.add_child(bg)

	var main_vbox := VBoxContainer.new()
	main_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_vbox.offset_left   = 14.0
	main_vbox.offset_right  = -14.0
	main_vbox.offset_top    = 7.0
	main_vbox.offset_bottom = -7.0
	main_vbox.add_theme_constant_override("separation", 0)
	_bar_root.add_child(main_vbox)

	# ── Fila Superior: Hotbar Deslizante (Modo Dual: Piezas vs Herramientas) ───
	_slider_wrapper = Control.new()
	_slider_wrapper.custom_minimum_size = Vector2(0, 32)
	_slider_wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_wrapper.clip_contents = true
	main_vbox.add_child(_slider_wrapper)

	_slider_content = VBoxContainer.new()
	_slider_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slider_content.add_theme_constant_override("separation", 4)
	_slider_wrapper.add_child(_slider_content)

	# ── Fila única de Herramientas (sin atajos de bloques comunes, estilo HudTerrainBuild) ──
	_hotbar_container = HBoxContainer.new()
	_hotbar_container.visible = false
	_slider_content.add_child(_hotbar_container)

	_mode_toggle_btn = Button.new()
	_mode_toggle_btn.visible = false

	# ── Esquina Superior Derecha: Catálogo [Tab] y Atajos [F1] ─────────────────
	_top_right_bar = HBoxContainer.new()
	_top_right_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_top_right_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_top_right_bar.offset_top = 12.0
	_top_right_bar.offset_right = -14.0
	_top_right_bar.offset_bottom = 44.0
	_top_right_bar.add_theme_constant_override("separation", 6)
	add_child(_top_right_bar)

	var cat_btn := Button.new()
	cat_btn.text = "📚 Catálogo [Tab]"
	cat_btn.custom_minimum_size = Vector2(115, 30)
	cat_btn.add_theme_font_size_override("font_size", 11)
	cat_btn.focus_mode = Control.FOCUS_NONE
	var style_cat := StyleBoxFlat.new()
	style_cat.bg_color = Color(0.16, 0.20, 0.30, 0.90)
	style_cat.border_color = Color(0.4, 0.6, 0.9)
	style_cat.set_border_width_all(1)
	style_cat.set_corner_radius_all(6)
	cat_btn.add_theme_stylebox_override("normal", style_cat)
	cat_btn.pressed.connect(func(): open_catalog_requested.emit())
	_top_right_bar.add_child(cat_btn)

	var btn_shortcuts := Button.new()
	btn_shortcuts.text = "⌨️ [F1] Atajos"
	btn_shortcuts.custom_minimum_size = Vector2(102, 30)
	btn_shortcuts.add_theme_font_size_override("font_size", 11)
	btn_shortcuts.focus_mode = Control.FOCUS_NONE
	var style_sc := StyleBoxFlat.new()
	style_sc.bg_color = Color(0.14, 0.20, 0.18, 0.90)
	style_sc.border_color = Color(0.35, 0.85, 0.55)
	style_sc.set_border_width_all(1)
	style_sc.set_corner_radius_all(6)
	btn_shortcuts.add_theme_stylebox_override("normal", style_sc)
	btn_shortcuts.pressed.connect(func(): shortcuts_requested.emit())
	_top_right_bar.add_child(btn_shortcuts)

	# ── Fila de Herramientas en barra inferior (centrada) ─────────────────────
	_tools_container = HBoxContainer.new()
	_tools_container.custom_minimum_size = Vector2(0, 30)
	_tools_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tools_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_tools_container.add_theme_constant_override("separation", 6)
	_slider_content.add_child(_tools_container)

	for i in TOOLS_CONFIG.size():
		var data: Dictionary = TOOLS_CONFIG[i]
		var btn := Button.new()
		btn.text = "[%s] %s" % [data["key"], data["label"]]
		btn.custom_minimum_size = Vector2(98, 30)
		btn.add_theme_font_size_override("font_size", 11)
		btn.focus_mode = Control.FOCUS_NONE

		var t_col: Color = data["color"]
		var style_t := StyleBoxFlat.new()
		style_t.bg_color = Color(0.13, 0.15, 0.19, 0.88)
		style_t.border_color = t_col.darkened(0.2)
		style_t.set_border_width_all(1)
		style_t.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("normal", style_t)

		var slot_action: int = data["action"]
		btn.pressed.connect(func():
			_on_tool_hotbar_pressed(slot_action)
		)
		_tools_container.add_child(btn)
		_tool_buttons.append(btn)

	var btn_undo_t := Button.new()
	btn_undo_t.text = "↩️ Deshacer"
	btn_undo_t.custom_minimum_size = Vector2(85, 30)
	btn_undo_t.add_theme_font_size_override("font_size", 11)
	btn_undo_t.focus_mode = Control.FOCUS_NONE
	btn_undo_t.pressed.connect(func(): undo_requested.emit())
	_tools_container.add_child(btn_undo_t)

	var btn_redo_t := Button.new()
	btn_redo_t.text = "↪️ Rehacer"
	btn_redo_t.custom_minimum_size = Vector2(85, 30)
	btn_redo_t.add_theme_font_size_override("font_size", 11)
	btn_redo_t.focus_mode = Control.FOCUS_NONE
	btn_redo_t.pressed.connect(func(): redo_requested.emit())
	_tools_container.add_child(btn_redo_t)

	# ── Recuadro centrado sobre la barra: Bloque seleccionado (solo en Construir) ──
	var sel_center := CenterContainer.new()
	sel_center.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	sel_center.offset_top = -84.0
	sel_center.offset_bottom = -52.0
	sel_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sel_center)

	_selected_piece_btn = Button.new()
	_selected_piece_btn.name = "SelectedPiecePill"
	_selected_piece_btn.text = "🧱 Bloque ▾"
	_selected_piece_btn.custom_minimum_size = Vector2(150, 28)
	_selected_piece_btn.add_theme_font_size_override("font_size", 12)
	_selected_piece_btn.add_theme_color_override("font_color", Color(0.45, 0.88, 0.75))
	_selected_piece_btn.focus_mode = Control.FOCUS_NONE
	_selected_piece_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st_sel := StyleBoxFlat.new()
	st_sel.bg_color = Color(0.08, 0.10, 0.14, 0.90)
	st_sel.border_color = Color(0.25, 0.55, 0.85, 0.70)
	st_sel.set_border_width_all(1)
	st_sel.set_corner_radius_all(6)
	st_sel.content_margin_left = 14.0
	st_sel.content_margin_right = 14.0
	st_sel.content_margin_top = 4.0
	st_sel.content_margin_bottom = 4.0
	_selected_piece_btn.add_theme_stylebox_override("normal", st_sel)
	_selected_piece_btn.pressed.connect(_toggle_recent_parts_popup)
	sel_center.add_child(_selected_piece_btn)

	# Desplegable de últimos 9 bloques seleccionados
	var rec_center := CenterContainer.new()
	rec_center.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rec_center.offset_top = -230.0
	rec_center.offset_bottom = -90.0
	rec_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rec_center)

	_recent_parts_panel = PanelContainer.new()
	_recent_parts_panel.name = "RecentPartsPopup"
	_recent_parts_panel.visible = false
	var st_rec := StyleBoxFlat.new()
	st_rec.bg_color = Color(0.07, 0.09, 0.13, 0.96)
	st_rec.border_color = Color(0.25, 0.65, 0.85, 0.85)
	st_rec.set_border_width_all(1)
	st_rec.set_corner_radius_all(8)
	st_rec.set_content_margin_all(10)
	_recent_parts_panel.add_theme_stylebox_override("panel", st_rec)
	rec_center.add_child(_recent_parts_panel)

	var rec_vbox := VBoxContainer.new()
	rec_vbox.add_theme_constant_override("separation", 6)
	_recent_parts_panel.add_child(rec_vbox)

	var rec_hdr := Label.new()
	rec_hdr.text = "🕘 Últimos Bloques (máx. 9)"
	rec_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rec_hdr.add_theme_font_size_override("font_size", 11)
	rec_hdr.add_theme_color_override("font_color", Color(0.45, 0.88, 0.75))
	rec_vbox.add_child(rec_hdr)

	_recent_parts_grid = GridContainer.new()
	_recent_parts_grid.columns = 3
	_recent_parts_grid.add_theme_constant_override("h_separation", 6)
	_recent_parts_grid.add_theme_constant_override("v_separation", 6)
	rec_vbox.add_child(_recent_parts_grid)
	_rebuild_recent_parts_grid()

	# ── Recuadro de 3 herramientas agrupadas (Cablear / Cadena-Oruga / Config) ─
	_link_tools_panel = PanelContainer.new()
	_link_tools_panel.name = "LinkToolsSubBar"
	_link_tools_panel.visible = false
	var st_lt := StyleBoxFlat.new()
	st_lt.bg_color = Color(0.08, 0.10, 0.14, 0.92)
	st_lt.border_color = Color(0.20, 0.70, 0.85, 0.75)
	st_lt.set_border_width_all(1)
	st_lt.set_corner_radius_all(6)
	st_lt.content_margin_left = 8.0
	st_lt.content_margin_right = 8.0
	st_lt.content_margin_top = 4.0
	st_lt.content_margin_bottom = 4.0
	_link_tools_panel.add_theme_stylebox_override("panel", st_lt)
	sel_center.add_child(_link_tools_panel)

	var lt_hbox := HBoxContainer.new()
	lt_hbox.add_theme_constant_override("separation", 6)
	_link_tools_panel.add_child(lt_hbox)

	var link_defs := [
		{ "mode": 3, "label": "🔌 Cablear",      "color": Color(0.15, 0.75, 0.85) },
		{ "mode": 4, "label": "⛓️ Cadena/Oruga", "color": Color(0.55, 0.45, 0.85) },
		{ "mode": 5, "label": "⚙️ Config [C]",   "color": Color(0.65, 0.55, 0.25) },
	]
	for ld in link_defs:
		var m_id: int = int(ld["mode"])
		var lbtn := Button.new()
		lbtn.text = str(ld["label"])
		lbtn.custom_minimum_size = Vector2(118, 26)
		lbtn.add_theme_font_size_override("font_size", 11)
		lbtn.focus_mode = Control.FOCUS_NONE
		lbtn.set_meta("accent_color", ld["color"])
		lbtn.pressed.connect(func(): submode_selected.emit(m_id))
		lt_hbox.add_child(lbtn)
		_link_tool_buttons[m_id] = lbtn

	# ── Recuadro de 3 herramientas agrupadas para Moldear (Extensor / Cincel / Espejo) ─
	_mold_tools_panel = PanelContainer.new()
	_mold_tools_panel.name = "MoldToolsSubBar"
	_mold_tools_panel.visible = false
	var st_mt := StyleBoxFlat.new()
	st_mt.bg_color = Color(0.08, 0.10, 0.14, 0.92)
	st_mt.border_color = Color(0.20, 0.75, 0.45, 0.75)
	st_mt.set_border_width_all(1)
	st_mt.set_corner_radius_all(6)
	st_mt.content_margin_left = 8.0
	st_mt.content_margin_right = 8.0
	st_mt.content_margin_top = 4.0
	st_mt.content_margin_bottom = 4.0
	_mold_tools_panel.add_theme_stylebox_override("panel", st_mt)
	sel_center.add_child(_mold_tools_panel)

	var mt_hbox := HBoxContainer.new()
	mt_hbox.add_theme_constant_override("separation", 6)
	_mold_tools_panel.add_child(mt_hbox)

	var mold_defs := [
		{ "mode": 1, "label": "🟢 Extensor", "color": Color(0.15, 0.70, 0.35) },
		{ "mode": 2, "label": "🟠 Cincel",   "color": Color(0.85, 0.45, 0.15) },
	]
	for md in mold_defs:
		var m_id: int = int(md["mode"])
		var mbtn := Button.new()
		mbtn.text = str(md["label"])
		mbtn.custom_minimum_size = Vector2(110, 26)
		mbtn.add_theme_font_size_override("font_size", 11)
		mbtn.focus_mode = Control.FOCUS_NONE
		mbtn.set_meta("accent_color", md["color"])
		mbtn.pressed.connect(func(): submode_selected.emit(m_id))
		mt_hbox.add_child(mbtn)
		_mold_tool_buttons[m_id] = mbtn

	_mold_mirror_btn = Button.new()
	_mold_mirror_btn.text = "🪞 Espejo: OFF"
	_mold_mirror_btn.custom_minimum_size = Vector2(118, 26)
	_mold_mirror_btn.add_theme_font_size_override("font_size", 11)
	_mold_mirror_btn.focus_mode = Control.FOCUS_NONE
	_mold_mirror_btn.pressed.connect(func(): mirror_toggled.emit())
	mt_hbox.add_child(_mold_mirror_btn)
	set_mirror_mode_active(false)

	var mold_rot_btn := Button.new()
	mold_rot_btn.text = "🔄 Rotar [R]"
	mold_rot_btn.custom_minimum_size = Vector2(102, 26)
	mold_rot_btn.add_theme_font_size_override("font_size", 11)
	mold_rot_btn.focus_mode = Control.FOCUS_NONE
	var rst_rot := StyleBoxFlat.new()
	rst_rot.bg_color = Color(0.12, 0.14, 0.18, 0.88)
	rst_rot.border_color = Color(0.35, 0.70, 0.90)
	rst_rot.set_border_width_all(1)
	rst_rot.set_corner_radius_all(4)
	mold_rot_btn.add_theme_stylebox_override("normal", rst_rot)
	mold_rot_btn.pressed.connect(func(): rotate_requested.emit())
	mt_hbox.add_child(mold_rot_btn)

	# ── Recuadro de 3 herramientas agrupadas para Inspección (Viento / Centrar / Chequeos) ─
	_inspect_tools_panel = PanelContainer.new()
	_inspect_tools_panel.name = "InspectToolsSubBar"
	_inspect_tools_panel.visible = false
	var st_it := StyleBoxFlat.new()
	st_it.bg_color = Color(0.08, 0.10, 0.14, 0.92)
	st_it.border_color = Color(0.45, 0.65, 0.90, 0.75)
	st_it.set_border_width_all(1)
	st_it.set_corner_radius_all(6)
	st_it.content_margin_left = 8.0
	st_it.content_margin_right = 8.0
	st_it.content_margin_top = 4.0
	st_it.content_margin_bottom = 4.0
	_inspect_tools_panel.add_theme_stylebox_override("panel", st_it)
	sel_center.add_child(_inspect_tools_panel)

	var it_hbox := HBoxContainer.new()
	it_hbox.add_theme_constant_override("separation", 6)
	_inspect_tools_panel.add_child(it_hbox)

	var inspect_defs := [
		{ "id": "wind",   "label": "🌬️ Viento [V]",   "color": Color(0.30, 0.70, 0.80) },
		{ "id": "focus",  "label": "🎯 Centrar [F]",  "color": Color(0.70, 0.70, 0.20) },
		{ "id": "checks", "label": "🔧 Chequeos [X]", "color": Color(0.35, 0.65, 0.95) },
	]
	for idf in inspect_defs:
		var ibtn := Button.new()
		ibtn.text = str(idf["label"])
		ibtn.custom_minimum_size = Vector2(118, 26)
		ibtn.add_theme_font_size_override("font_size", 11)
		ibtn.focus_mode = Control.FOCUS_NONE
		var ist := StyleBoxFlat.new()
		ist.bg_color = Color(0.12, 0.14, 0.18, 0.88)
		ist.border_color = (idf["color"] as Color).darkened(0.25)
		ist.set_border_width_all(1)
		ist.set_corner_radius_all(4)
		ibtn.add_theme_stylebox_override("normal", ist)
		var act_id: String = str(idf["id"])
		ibtn.pressed.connect(func() -> void:
			match act_id:
				"wind": wind_tunnel_toggled.emit()
				"focus": focus_requested.emit()
				"checks": vehicle_checks_requested.emit()
		)
		it_hbox.add_child(ibtn)

	# Telemetría / Avisos (solo visible en Modo Conducir o ante advertencias)
	_rot_label = Label.new()
	_drive_telemetry_panel = PanelContainer.new()
	_drive_telemetry_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_drive_telemetry_panel.offset_left = 14.0
	_drive_telemetry_panel.offset_right = -14.0
	_drive_telemetry_panel.offset_top = -40.0
	_drive_telemetry_panel.offset_bottom = -6.0
	_drive_telemetry_panel.visible = false
	var st_tel := StyleBoxFlat.new()
	st_tel.bg_color = Color(0.06, 0.08, 0.12, 0.88)
	st_tel.set_corner_radius_all(6)
	st_tel.set_content_margin_all(6)
	_drive_telemetry_panel.add_theme_stylebox_override("panel", st_tel)
	add_child(_drive_telemetry_panel)

	_info_label = Label.new()
	_info_label.text = ""
	_info_label.add_theme_font_size_override("font_size", 12)
	_info_label.add_theme_color_override("font_color", Color(0.55, 0.85, 0.55))
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drive_telemetry_panel.add_child(_info_label)

# ─── Submodos y Deshacer/Rehacer ───────────────────────────────────────────────
func set_submode(mode: int, mode_name: String = "") -> void:
	_current_submode = mode
	for i in _submode_buttons.size():
		var btn := _submode_buttons[i]
		var is_sel := (i == mode)
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(3)
		if is_sel:
			var colors := [
				Color(0.20, 0.45, 0.85, 0.95), # Construir
				Color(0.15, 0.70, 0.35, 0.95), # Extensor
				Color(0.85, 0.45, 0.15, 0.95), # Cincel
				Color(0.15, 0.75, 0.85, 0.95), # Cablear
			]
			style.bg_color = colors[clampi(i, 0, 3)]
			style.border_color = Color.WHITE
			style.set_border_width_all(1)
		else:
			style.bg_color = Color(0.12, 0.14, 0.18, 0.85)
			style.border_color = Color(0.3, 0.3, 0.35)
			style.set_border_width_all(1)
		btn.add_theme_stylebox_override("normal", style)

	_inspect_bar_open = false
	_update_selected_piece_visibility()
	for dict_btns in [_link_tool_buttons, _mold_tool_buttons]:
		for m_id in dict_btns.keys():
			var lbtn: Button = dict_btns[m_id]
			var is_l_sel: bool = (int(m_id) == mode)
			var l_col: Color = lbtn.get_meta("accent_color", Color(0.2, 0.7, 0.85))
			var lst := StyleBoxFlat.new()
			lst.set_corner_radius_all(4)
			lst.set_border_width_all(1)
			if is_l_sel:
				lst.bg_color = l_col.darkened(0.25)
				lst.border_color = Color.WHITE
			else:
				lst.bg_color = Color(0.12, 0.14, 0.18, 0.88)
				lst.border_color = l_col.darkened(0.35)
			lbtn.add_theme_stylebox_override("normal", lst)
	if _info_label != null:
		match mode:
			0: # BUILD
				_info_label.text = "[Clic Izq] Colocar    [Clic Der] Borrar    [T] Modo Herramienta    [Alt+Z] Deshacer    [Space] Conducir"
				_info_label.add_theme_color_override("font_color", Color(0.50, 0.50, 0.50))
			1: # EXTENDER
				_info_label.text = "🟢 [Clic Izq] Alargar / Aumentar pieza    [Clic Der] Cincelar    [Alt+Z] Deshacer    [Alt+Y] Rehacer"
				_info_label.add_theme_color_override("font_color", Color(0.3, 0.95, 0.5))
			2: # CHISEL
				_info_label.text = "🟠 [Clic Izq] Recortar / Reducir pieza    [Clic Der] Extender    [Alt+Z] Deshacer    [Alt+Y] Rehacer"
				_info_label.add_theme_color_override("font_color", Color(1.0, 0.65, 0.2))
			3: # WIRING
				_info_label.text = "🔌 [Clic Izq] Conectar / Ciclar Dirección    [Clic Der] Desconectar    [Shift+Clic] Módulo Central"
				_info_label.add_theme_color_override("font_color", Color(0.2, 0.9, 1.0))

func show_history_action(desc: String) -> void:
	if _info_label != null:
		_info_label.text = desc
		_info_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.3))

# ─── Dual Hotbar Deslizante y Modo Espejo (Etapa 5) ───────────────────────────
func _on_tool_hotbar_pressed(action: int) -> void:
	match action:
		0:
			_inspect_bar_open = false
			if _current_submode == 0:
				open_catalog_requested.emit()
			else:
				submode_selected.emit(0)
		1:
			_inspect_bar_open = false
			submode_selected.emit(1)
		2:
			_inspect_bar_open = false
			submode_selected.emit(2)
		3:
			_inspect_bar_open = false
			submode_selected.emit(3)
		4:
			mirror_toggled.emit()
		5:
			_inspect_bar_open = not _inspect_bar_open
			_update_selected_piece_visibility()
		6:
			focus_requested.emit()
		7:
			_inspect_bar_open = false
			submode_selected.emit(4)
		8:
			_inspect_bar_open = false
			submode_selected.emit(5)
	tool_slot_selected.emit(action)

func toggle_hotbar_mode() -> int:
	var next_m: int = 1 if _current_hotbar_mode == 0 else 0
	set_hotbar_mode(next_m)
	hotbar_mode_toggled.emit()
	return _current_hotbar_mode

func set_hotbar_mode(mode: int) -> void:
	_current_hotbar_mode = clampi(mode, 0, 1)
	var target_y: float = 0.0 if _current_hotbar_mode == 0 else -34.0
	if is_instance_valid(_hotbar_tween) and _hotbar_tween.is_running():
		_hotbar_tween.kill()
	_hotbar_tween = create_tween()
	_hotbar_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hotbar_tween.tween_property(_slider_content, "position:y", target_y, 0.22)

func set_mirror_mode_active(active: bool) -> void:
	if _mirror_status_label != null:
		if active:
			_mirror_status_label.text = "🪞 ON"
			_mirror_status_label.add_theme_color_override("font_color", Color(0.2, 0.95, 1.0))
		else:
			_mirror_status_label.text = "🪞 OFF"
			_mirror_status_label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.60))
	if _mold_mirror_btn != null:
		_mold_mirror_btn.text = "🪞 Espejo: ON" if active else "🪞 Espejo: OFF"
		var mst := StyleBoxFlat.new()
		mst.set_corner_radius_all(4)
		mst.set_border_width_all(1)
		if active:
			mst.bg_color = Color(0.15, 0.42, 0.52, 0.95)
			mst.border_color = Color(0.45, 0.90, 1.0)
		else:
			mst.bg_color = Color(0.12, 0.14, 0.18, 0.88)
			mst.border_color = Color(0.30, 0.45, 0.52)
		_mold_mirror_btn.add_theme_stylebox_override("normal", mst)

# ─── API pública de Build Mode ────────────────────────────────────────────────
func select_hotbar_slot(slot_idx: int) -> void:
	_active_hotbar_idx = slot_idx
	for i in _hotbar_buttons.size():
		var btn := _hotbar_buttons[i]
		var is_sel := (i == slot_idx)
		var style: StyleBoxFlat = btn.get_theme_stylebox("normal").duplicate()
		if is_sel:
			style.bg_color = Color(0.25, 0.45, 0.70, 0.95)
			style.border_color = Color(1.0, 1.0, 1.0)
			style.set_border_width_all(2)
		else:
			var ptype: int = HOTBAR_CONFIG[i]["type"]
			var cat: int = PartData.get_props(ptype).category
			var cat_col: Color = CAT_COLORS.get(cat, CAT_COLORS[255])
			style.bg_color = Color(0.12, 0.14, 0.18, 0.85)
			style.border_color = cat_col.darkened(0.3)
			style.set_border_width_all(1)
		btn.add_theme_stylebox_override("normal", style)

func _update_selected_piece_visibility() -> void:
	var show_inspect: bool = (not _current_mode_is_drive) and _inspect_bar_open
	if is_instance_valid(_inspect_tools_panel):
		_inspect_tools_panel.visible = show_inspect
	if is_instance_valid(_selected_piece_btn):
		_selected_piece_btn.visible = (not _current_mode_is_drive) and (not show_inspect) and (_current_submode == 0)
	if is_instance_valid(_recent_parts_panel) and ((_current_mode_is_drive) or show_inspect or (_current_submode != 0)):
		_recent_parts_panel.visible = false
	if is_instance_valid(_mold_tools_panel):
		_mold_tools_panel.visible = (not _current_mode_is_drive) and (not show_inspect) and (_current_submode in [1, 2])
	if is_instance_valid(_link_tools_panel):
		_link_tools_panel.visible = (not _current_mode_is_drive) and (not show_inspect) and (_current_submode in [3, 4, 5])

func get_active_tool_context() -> String:
	if _current_mode_is_drive:
		return "drive"
	if _inspect_bar_open:
		return "inspect"
	if _current_submode in [1, 2]:
		return "mold"
	if _current_submode in [3, 4, 5]:
		return "link"
	return "build"

func _toggle_recent_parts_popup() -> void:
	if is_instance_valid(_recent_parts_panel):
		_recent_parts_panel.visible = not _recent_parts_panel.visible
		if _recent_parts_panel.visible:
			_rebuild_recent_parts_grid()

func _rebuild_recent_parts_grid() -> void:
	if not is_instance_valid(_recent_parts_grid):
		return
	for ch in _recent_parts_grid.get_children():
		ch.queue_free()
	var active_pt: int = _recent_parts[0] if not _recent_parts.is_empty() else 1
	for pt in _recent_parts:
		var rbtn := Button.new()
		rbtn.text = PartData.get_part_name(pt)
		rbtn.custom_minimum_size = Vector2(138, 28)
		rbtn.add_theme_font_size_override("font_size", 11)
		rbtn.focus_mode = Control.FOCUS_NONE
		var rst := StyleBoxFlat.new()
		rst.set_corner_radius_all(4)
		rst.set_border_width_all(1)
		if pt == active_pt:
			rst.bg_color = Color(0.15, 0.35, 0.55, 0.95)
			rst.border_color = Color(0.45, 0.90, 0.80)
		else:
			rst.bg_color = Color(0.12, 0.14, 0.18, 0.90)
			rst.border_color = Color(0.30, 0.35, 0.45)
		rbtn.add_theme_stylebox_override("normal", rst)
		var pt_cap: int = pt
		rbtn.pressed.connect(func() -> void:
			_recent_parts_panel.visible = false
			hotbar_selected.emit(pt_cap)
			update_selected_piece(pt_cap)
		)
		_recent_parts_grid.add_child(rbtn)

func update_selected_piece(part_type: int) -> void:
	if _selected_piece_btn != null:
		_selected_piece_btn.text = "🧱 %s ▾" % PartData.get_part_name(part_type)
	var idx_found: int = _recent_parts.find(part_type)
	if idx_found != -1:
		_recent_parts.remove_at(idx_found)
	_recent_parts.push_front(part_type)
	if _recent_parts.size() > 9:
		_recent_parts.resize(9)
	if is_instance_valid(_recent_parts_panel) and _recent_parts_panel.visible:
		_rebuild_recent_parts_grid()
	# Actualizar highlight en el hotbar si coincide
	for i in HOTBAR_CONFIG.size():
		if HOTBAR_CONFIG[i]["type"] == part_type:
			select_hotbar_slot(i)
			return
	select_hotbar_slot(-1)

func update_powertrain_status(summary: String, _ratio: float) -> void:
	if _powertrain_label != null:
		_powertrain_label.text = summary

func update_rotation(direction: int) -> void:
	if direction >= 0 and direction < DIR_NAMES.size() and _rot_label != null:
		_rot_label.text = DIR_NAMES[direction]

func set_rotation_active(active: bool) -> void:
	if _rot_label != null:
		if active:
			_rot_label.add_theme_color_override("font_color", Color(0.2, 0.95, 1.0))
		else:
			_rot_label.add_theme_color_override("font_color", Color(0.70, 1.0, 0.70))
	if not active:
		set_build_mode_hints()

func show_warning(msg: String, is_blocking: bool = false) -> void:
	if _drive_telemetry_panel != null:
		_drive_telemetry_panel.visible = true
	if _info_label != null:
		_info_label.text = msg
		_info_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35) if is_blocking else Color(1.0, 0.85, 0.25))

func set_build_mode_hints() -> void:
	_current_mode_is_drive = false
	if is_instance_valid(_bar_root):
		_bar_root.visible = true
	if is_instance_valid(_slider_wrapper):
		_slider_wrapper.visible = true
	if is_instance_valid(_top_right_bar):
		_top_right_bar.visible = true
	if is_instance_valid(_drive_telemetry_panel):
		_drive_telemetry_panel.visible = false
	_update_selected_piece_visibility()

func set_drive_mode_hints() -> void:
	_current_mode_is_drive = true
	if is_instance_valid(_bar_root):
		_bar_root.visible = false
	if is_instance_valid(_slider_wrapper):
		_slider_wrapper.visible = false
	if is_instance_valid(_top_right_bar):
		_top_right_bar.visible = false
	_inspect_bar_open = false
	_update_selected_piece_visibility()
	if is_instance_valid(_drive_telemetry_panel):
		_drive_telemetry_panel.visible = true
	if _info_label != null:
		_info_label.text = "[WASD / Flechas] Conducir    [Espacio] Freno    [Space] Volver a Construir"
		_info_label.add_theme_color_override("font_color", Color(0.55, 0.85, 0.55))

func update_drive_telemetry(ratio_str: String, rpm: float, torque_nm: float, speed_kmh: float = 0.0, power_band: String = "", steer_info: String = "", aero_info: String = "", surface_info: String = "") -> void:
	if _info_label != null:
		var steer_suffix: String = (" | " + steer_info) if not steer_info.is_empty() else ""
		var aero_suffix: String = (" | " + aero_info) if not aero_info.is_empty() else ""
		var surf_suffix: String = (" | " + surface_info) if not surface_info.is_empty() else ""
		_info_label.text = "🏎️ %3.0f km/h  |  %4d RPM  |  %s  |  %4.0f Nm%s%s%s" % [
			speed_kmh, int(rpm), ratio_str, torque_nm, steer_suffix, aero_suffix, surf_suffix
		]
		_info_label.add_theme_color_override("font_color", Color(0.4, 0.95, 0.7))

# ─── Interno ───────────────────────────────────────────────────────────────────
func _cat_name_for(cat: int) -> String:
	match cat:
		0: return "VIGAS"
		1: return "CONECTORES"
		2: return "MECÁNICA"
		3: return "MOTORES"
		4: return "ESPECIALES"
		_: return "PIEZA"
