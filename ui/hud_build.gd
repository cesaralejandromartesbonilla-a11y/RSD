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
	{ "key": "1", "action": 0, "label": "🔨 Construir", "color": Color(0.20, 0.45, 0.85) },
	{ "key": "2", "action": 1, "label": "🟢 Extensor",  "color": Color(0.15, 0.70, 0.35) },
	{ "key": "3", "action": 2, "label": "🟠 Cincel",    "color": Color(0.85, 0.45, 0.15) },
	{ "key": "4", "action": 3, "label": "🔌 Cablear",   "color": Color(0.15, 0.75, 0.85) },
	{ "key": "5", "action": 4, "label": "🪞 Espejo [M]","color": Color(0.40, 0.80, 0.90) },
	{ "key": "6", "action": 5, "label": "🌬️ Viento [V]","color": Color(0.30, 0.70, 0.80) },
	{ "key": "7", "action": 6, "label": "🎯 Centrar [F]","color": Color(0.70, 0.70, 0.20) },
	{ "key": "8", "action": 7, "label": "📚 Catálogo",  "color": Color(0.40, 0.50, 0.80) },
]

# ─── Nodos internos ────────────────────────────────────────────────────────────
var _bar_root: Control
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
	_bar_root.custom_minimum_size = Vector2(0, 92)
	_bar_root.offset_top    = -92.0
	_bar_root.offset_bottom = 0.0
	_bar_root.focus_mode = Control.FOCUS_NONE
	add_child(_bar_root)

	# Fondo semitransparente con borde superior sutil
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.10, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar_root.add_child(bg)

	var main_vbox := VBoxContainer.new()
	main_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_vbox.offset_left   = 14.0
	main_vbox.offset_right  = -14.0
	main_vbox.offset_top    = 6.0
	main_vbox.offset_bottom = -6.0
	main_vbox.add_theme_constant_override("separation", 6)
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

	# ── Fila 0: Hotbar de Piezas (1..8) ───────────────────────────────────────
	_hotbar_container = HBoxContainer.new()
	_hotbar_container.custom_minimum_size = Vector2(0, 30)
	_hotbar_container.add_theme_constant_override("separation", 6)
	_slider_content.add_child(_hotbar_container)

	_mode_toggle_btn = Button.new()
	_mode_toggle_btn.text = "🔄 [G] 📦 Piezas"
	_mode_toggle_btn.custom_minimum_size = Vector2(115, 30)
	_mode_toggle_btn.add_theme_font_size_override("font_size", 11)
	_mode_toggle_btn.focus_mode = Control.FOCUS_NONE
	var style_mbtn := StyleBoxFlat.new()
	style_mbtn.bg_color = Color(0.18, 0.22, 0.32, 0.90)
	style_mbtn.border_color = Color(0.4, 0.6, 0.95)
	style_mbtn.set_border_width_all(1)
	style_mbtn.set_corner_radius_all(4)
	_mode_toggle_btn.add_theme_stylebox_override("normal", style_mbtn)
	_mode_toggle_btn.pressed.connect(func(): toggle_hotbar_mode())
	_hotbar_container.add_child(_mode_toggle_btn)

	for i in HOTBAR_CONFIG.size():
		var data: Dictionary = HOTBAR_CONFIG[i]
		var btn := Button.new()
		btn.text = "[%s] %s" % [data["key"], data["label"]]
		btn.custom_minimum_size = Vector2(98, 30)
		btn.add_theme_font_size_override("font_size", 11)
		btn.focus_mode = Control.FOCUS_NONE

		var ptype: int = data["type"]
		var cat: int = PartData.get_props(ptype).category
		var cat_col: Color = CAT_COLORS.get(cat, CAT_COLORS[255])

		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.12, 0.14, 0.18, 0.85)
		style.border_color = cat_col.darkened(0.3)
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("normal", style)

		var style_hover := StyleBoxFlat.new()
		style_hover.bg_color = cat_col.darkened(0.5)
		style_hover.border_color = cat_col
		style_hover.set_border_width_all(2)
		style_hover.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("hover", style_hover)

		var idx_cap := i
		btn.pressed.connect(func():
			select_hotbar_slot(idx_cap)
			hotbar_selected.emit(data["type"])
		)

		_hotbar_container.add_child(btn)
		_hotbar_buttons.append(btn)

	# Botón adicional para abrir Catálogo completo
	var cat_btn := Button.new()
	cat_btn.text = "📚 Catálogo [Tab]"
	cat_btn.custom_minimum_size = Vector2(110, 30)
	cat_btn.add_theme_font_size_override("font_size", 11)
	cat_btn.focus_mode = Control.FOCUS_NONE
	var style_cat := StyleBoxFlat.new()
	style_cat.bg_color = Color(0.20, 0.22, 0.30, 0.8)
	style_cat.border_color = Color(0.4, 0.6, 0.9)
	style_cat.set_border_width_all(1)
	style_cat.set_corner_radius_all(4)
	cat_btn.add_theme_stylebox_override("normal", style_cat)
	cat_btn.pressed.connect(func(): open_catalog_requested.emit())
	_hotbar_container.add_child(cat_btn)

	# Botones de Guardar y Cargar Planos (Ctrl+S / Ctrl+L)
	var save_btn := Button.new()
	save_btn.text = "💾 Guardar"
	save_btn.custom_minimum_size = Vector2(85, 30)
	save_btn.add_theme_font_size_override("font_size", 11)
	save_btn.focus_mode = Control.FOCUS_NONE
	var style_s := StyleBoxFlat.new()
	style_s.bg_color = Color(0.15, 0.30, 0.22, 0.85)
	style_s.border_color = Color(0.35, 0.80, 0.45)
	style_s.set_border_width_all(1)
	style_s.set_corner_radius_all(4)
	save_btn.add_theme_stylebox_override("normal", style_s)
	save_btn.pressed.connect(func(): open_save_requested.emit())
	_hotbar_container.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.text = "📂 Planos"
	load_btn.custom_minimum_size = Vector2(85, 30)
	load_btn.add_theme_font_size_override("font_size", 11)
	load_btn.focus_mode = Control.FOCUS_NONE
	var style_l := StyleBoxFlat.new()
	style_l.bg_color = Color(0.25, 0.25, 0.15, 0.85)
	style_l.border_color = Color(0.85, 0.75, 0.25)
	style_l.set_border_width_all(1)
	style_l.set_corner_radius_all(4)
	load_btn.add_theme_stylebox_override("normal", style_l)
	load_btn.pressed.connect(func(): open_load_requested.emit())
	_hotbar_container.add_child(load_btn)

	# ── Fila 1: Hotbar de Herramientas (1..8) ──────────────────────────────────
	_tools_container = HBoxContainer.new()
	_tools_container.custom_minimum_size = Vector2(0, 30)
	_tools_container.add_theme_constant_override("separation", 6)
	_slider_content.add_child(_tools_container)

	var mode_toggle_tools := Button.new()
	mode_toggle_tools.text = "🔄 [G] 🛠️ Herramientas"
	mode_toggle_tools.custom_minimum_size = Vector2(115, 30)
	mode_toggle_tools.add_theme_font_size_override("font_size", 11)
	mode_toggle_tools.focus_mode = Control.FOCUS_NONE
	var style_mt_tools := StyleBoxFlat.new()
	style_mt_tools.bg_color = Color(0.30, 0.20, 0.15, 0.90)
	style_mt_tools.border_color = Color(0.95, 0.60, 0.20)
	style_mt_tools.set_border_width_all(1)
	style_mt_tools.set_corner_radius_all(4)
	mode_toggle_tools.add_theme_stylebox_override("normal", style_mt_tools)
	mode_toggle_tools.pressed.connect(func(): toggle_hotbar_mode())
	_tools_container.add_child(mode_toggle_tools)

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

	# ── Fila Inferior: Orientación, Chequeos [X], Atajos [F1] y Feedback ──────
	var info_hbox := HBoxContainer.new()
	info_hbox.add_theme_constant_override("separation", 14)
	main_vbox.add_child(info_hbox)

	# Dirección y orientación actual [R]
	var rot_col := VBoxContainer.new()
	rot_col.add_theme_constant_override("separation", 1)
	info_hbox.add_child(rot_col)

	var rot_title := Label.new()
	rot_title.text = "DIRECCIÓN [R]"
	rot_title.add_theme_font_size_override("font_size", 9)
	rot_title.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55))
	rot_col.add_child(rot_title)

	_rot_label = Label.new()
	_rot_label.text = "NORTH →"
	_rot_label.add_theme_font_size_override("font_size", 13)
	_rot_label.add_theme_color_override("font_color", Color(0.70, 1.0, 0.70))
	rot_col.add_child(_rot_label)

	var vsep1 := VSeparator.new()
	info_hbox.add_child(vsep1)

	# Botón de Chequeos del Vehículo & Transmisión [X]
	var btn_checks := Button.new()
	btn_checks.text = "🔧 [X] Chequeos"
	btn_checks.custom_minimum_size = Vector2(110, 26)
	btn_checks.add_theme_font_size_override("font_size", 11)
	btn_checks.focus_mode = Control.FOCUS_NONE
	var style_ch := StyleBoxFlat.new()
	style_ch.bg_color = Color(0.14, 0.18, 0.24, 0.9)
	style_ch.border_color = Color(0.35, 0.65, 0.95)
	style_ch.set_border_width_all(1)
	style_ch.set_corner_radius_all(4)
	btn_checks.add_theme_stylebox_override("normal", style_ch)
	btn_checks.pressed.connect(func(): vehicle_checks_requested.emit())
	info_hbox.add_child(btn_checks)

	# Botón de Atajos / Guía de Teclado [F1]
	var btn_shortcuts := Button.new()
	btn_shortcuts.text = "⌨️ [F1] Atajos"
	btn_shortcuts.custom_minimum_size = Vector2(100, 26)
	btn_shortcuts.add_theme_font_size_override("font_size", 11)
	btn_shortcuts.focus_mode = Control.FOCUS_NONE
	var style_sc := StyleBoxFlat.new()
	style_sc.bg_color = Color(0.14, 0.20, 0.18, 0.9)
	style_sc.border_color = Color(0.35, 0.85, 0.55)
	style_sc.set_border_width_all(1)
	style_sc.set_corner_radius_all(4)
	btn_shortcuts.add_theme_stylebox_override("normal", style_sc)
	btn_shortcuts.pressed.connect(func(): shortcuts_requested.emit())
	info_hbox.add_child(btn_shortcuts)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_hbox.add_child(spacer)

	# Feedback de acción / notificaciones
	_info_label = Label.new()
	_info_label.text = "[Clic Izq] Colocar    [Clic Der] Borrar    [Space] Conducir"
	_info_label.add_theme_font_size_override("font_size", 11)
	_info_label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55))
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info_hbox.add_child(_info_label)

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
		0: submode_selected.emit(0)
		1: submode_selected.emit(1)
		2: submode_selected.emit(2)
		3: submode_selected.emit(3)
		4: mirror_toggled.emit()
		5: wind_tunnel_toggled.emit()
		6: focus_requested.emit()
		7: open_catalog_requested.emit()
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

func update_selected_piece(part_type: int) -> void:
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
	if _info_label != null:
		_info_label.text = msg
		_info_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35) if is_blocking else Color(1.0, 0.85, 0.25))

func set_build_mode_hints() -> void:
	_current_mode_is_drive = false
	if is_instance_valid(_slider_wrapper):
		_slider_wrapper.visible = true
	if _info_label != null:
		_info_label.text = "[Clic Izq] Colocar    [Clic Der] Borrar    [Space] Conducir"
		_info_label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55))

func set_drive_mode_hints() -> void:
	_current_mode_is_drive = true
	if is_instance_valid(_slider_wrapper):
		_slider_wrapper.visible = false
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
