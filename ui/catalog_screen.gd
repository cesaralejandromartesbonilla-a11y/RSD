## catalog_screen.gd
## Catálogo de piezas — overlay fullscreen estilo Screw Drivers.
##
## Al abrirse:
##   • Oscurece la pantalla con un fondo semiopaco
##   • Desactiva el proceso del BuildMode (FPS sube — 3D deja de actualizar)
##   • Muestra categorías en columna izquierda + grid de piezas a la derecha
##   • Escape o seleccionar pieza → cierra y emite part_selected(type)
##
## Al cerrarse sin selección: emite catalog_closed(sin cambio)

class_name CatalogScreen
extends CanvasLayer

signal part_selected(part_type: int)
signal catalog_closed()

# ─── Constantes visuales ──────────────────────────────────────────────────────
const CAT_COLORS: Dictionary = {
	0: Color(0.35, 0.55, 0.90),  # BEAMS      — azul
	1: Color(0.40, 0.80, 0.50),  # CONNECTORS — verde
	2: Color(0.90, 0.75, 0.15),  # MECHANICS  — amarillo
	3: Color(0.95, 0.42, 0.12),  # ENGINES    — naranja rojo
	4: Color(0.75, 0.30, 0.80),  # SPECIALS   — morado
	5: Color(0.20, 0.85, 0.70),  # FACTORIES  — cian/verde industrial
}
const CAT_LABELS: Dictionary = {
	0: "🪵  Vigas",
	1: "🔗  Conectores",
	2: "⚙️  Mecánica",
	3: "⚡  Motores",
	4: "✨  Especiales",
	5: "🏭  Factorías",
}

# ─── Nodo de Build (se pausa al abrir) ────────────────────────────────────────
## Asignado por scene_setup al crear el catálogo
var build_mode_node: Node = null

# ─── Internos ─────────────────────────────────────────────────────────────────
var _active_cat:     int = 0
var _cat_buttons:    Array[Button] = []
var _piece_grid:     GridContainer
var _piece_scroll:   ScrollContainer
var _title_label:    Label
var _overlay:        ColorRect

# ─── Init ──────────────────────────────────────────────────────────────────────
func _ready() -> void:
	layer = 10   # encima de todo
	_build_ui()
	visible = false

# ─── Abrir / Cerrar ───────────────────────────────────────────────────────────
func open() -> void:
	visible = true
	# Pausar el 3D (buildmode deja de procesar → FPS sube)
	if build_mode_node:
		build_mode_node.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_category(_active_cat)

func close() -> void:
	visible = false
	# Reactivar el 3D
	if build_mode_node:
		build_mode_node.process_mode = Node.PROCESS_MODE_INHERIT
	catalog_closed.emit()

# ─── Input global ─────────────────────────────────────────────────────────────
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("open_catalog"):
		get_viewport().set_input_as_handled()
		close()

# ─── Construcción del UI ───────────────────────────────────────────────────────
func _build_ui() -> void:
	# Fondo oscuro semitransparente
	_overlay = ColorRect.new()
	_overlay.color = Color(0.0, 0.0, 0.0, 0.82)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	# Panel central (90% de pantalla)
	var panel_root := Control.new()
	panel_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_root.offset_left   =  60.0
	panel_root.offset_right  = -60.0
	panel_root.offset_top    =  40.0
	panel_root.offset_bottom = -40.0
	add_child(panel_root)

	# Fondo del panel
	var panel_bg := ColorRect.new()
	panel_bg.color = Color(0.09, 0.09, 0.13, 0.97)
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_root.add_child(panel_bg)

	# Layout principal H: [columna izquierda | contenido derecho]
	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 0)
	panel_root.add_child(hbox)

	# ── Columna izquierda: categorías ──────────────────────────────────────────
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(170, 0)
	left_col.add_theme_constant_override("separation", 2)
	var left_bg := StyleBoxFlat.new()
	left_bg.bg_color = Color(0.06, 0.06, 0.10, 1.0)
	# No se puede asignar stylebox a VBoxContainer directamente — usamos Panel
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(170, 0)
	var lbg := StyleBoxFlat.new()
	lbg.bg_color = Color(0.06, 0.06, 0.10, 1.0)
	left_panel.add_theme_stylebox_override("panel", lbg)
	hbox.add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 3)
	left_vbox.offset_left = 8.0; left_vbox.offset_right = -8.0
	left_vbox.offset_top = 12.0
	left_panel.add_child(left_vbox)

	# Título sección izquierda
	var cat_title := Label.new()
	cat_title.text = "CATEGORÍAS"
	cat_title.add_theme_font_size_override("font_size", 11)
	cat_title.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	cat_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_vbox.add_child(cat_title)
	left_vbox.add_child(HSeparator.new())

	# Botones de categoría
	for cat_id: int in CAT_LABELS.keys():
		var btn := Button.new()
		btn.text = CAT_LABELS[cat_id]
		btn.toggle_mode = true
		btn.button_pressed = (cat_id == _active_cat)
		btn.add_theme_font_size_override("font_size", 13)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Color de acento lateral
		var style_n := StyleBoxFlat.new()
		style_n.bg_color = Color(0.10, 0.10, 0.15)
		style_n.border_color = CAT_COLORS.get(cat_id, Color.GRAY).darkened(0.4)
		style_n.set_border_width_all(0)
		style_n.border_width_left = 3
		style_n.set_corner_radius_all(2)
		btn.add_theme_stylebox_override("normal", style_n)
		var style_p := StyleBoxFlat.new()
		style_p.bg_color = CAT_COLORS.get(cat_id, Color.GRAY).darkened(0.55)
		style_p.border_color = CAT_COLORS.get(cat_id, Color.GRAY)
		style_p.border_width_left = 4
		style_p.set_corner_radius_all(2)
		btn.add_theme_stylebox_override("pressed", style_p)
		var cat_capture := cat_id
		btn.pressed.connect(func():
			for b: Button in _cat_buttons:
				b.button_pressed = false
			btn.button_pressed = true
			_show_category(cat_capture)
		)
		left_vbox.add_child(btn)
		_cat_buttons.append(btn)

	# Relleno + botón cerrar
	left_vbox.add_child(Control.new())  # spacer
	var close_btn := Button.new()
	close_btn.text = "✕  Cerrar  [Esc]"
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.pressed.connect(close)
	left_vbox.add_child(close_btn)

	# ── Columna derecha: header + scroll de piezas ─────────────────────────────
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	right_col.offset_left = 12.0; right_col.offset_right = -12.0
	right_col.offset_top  = 12.0; right_col.offset_bottom = -12.0
	hbox.add_child(right_col)

	# Título dinámico de categoría
	_title_label = Label.new()
	_title_label.text = ""
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", Color(0.90, 0.90, 1.0))
	right_col.add_child(_title_label)

	var sep := HSeparator.new()
	right_col.add_child(sep)

	# Scroll + grid de piezas
	_piece_scroll = ScrollContainer.new()
	_piece_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_piece_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_col.add_child(_piece_scroll)

	_piece_grid = GridContainer.new()
	_piece_grid.columns = 4
	_piece_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_piece_grid.add_theme_constant_override("h_separation", 8)
	_piece_grid.add_theme_constant_override("v_separation", 8)
	_piece_scroll.add_child(_piece_grid)

# ─── Rellenar grid con piezas de una categoría ────────────────────────────────
func _show_category(cat_id: int) -> void:
	_active_cat = cat_id
	_title_label.text = CAT_LABELS.get(cat_id, "Categoría %d" % cat_id)
	var color: Color = CAT_COLORS.get(cat_id, Color(0.5, 0.5, 0.5))
	_title_label.add_theme_color_override("font_color", color.lightened(0.3))

	# Limpiar grid
	for child in _piece_grid.get_children():
		child.queue_free()

	var entries: Array = PartRegistry.get_by_category(cat_id)
	for entry: Variant in entries:
		_add_piece_card(entry, color)

# ─── Tarjeta de pieza ─────────────────────────────────────────────────────────
func _add_piece_card(entry: Variant, color: Color) -> void:
	var part_type: int   = entry.part_type
	var dname: String    = entry.display_name

	var card := Button.new()
	card.custom_minimum_size = Vector2(130, 80)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Estilo de la tarjeta
	var style_n := StyleBoxFlat.new()
	style_n.bg_color      = color.darkened(0.65)
	style_n.border_color  = color.darkened(0.2)
	style_n.set_border_width_all(1)
	style_n.set_corner_radius_all(6)
	card.add_theme_stylebox_override("normal", style_n)

	var style_h := StyleBoxFlat.new()
	style_h.bg_color      = color.darkened(0.4)
	style_h.border_color  = color
	style_h.set_border_width_all(2)
	style_h.set_corner_radius_all(6)
	card.add_theme_stylebox_override("hover", style_h)

	var style_p := StyleBoxFlat.new()
	style_p.bg_color      = color.darkened(0.2)
	style_p.border_color  = color.lightened(0.3)
	style_p.set_border_width_all(2)
	style_p.set_corner_radius_all(6)
	card.add_theme_stylebox_override("pressed", style_p)

	# Texto: nombre de la pieza
	card.text = dname
	card.add_theme_font_size_override("font_size", 12)
	card.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	card.autowrap_mode = TextServer.AUTOWRAP_WORD

	# Al hacer clic: seleccionar y cerrar
	var pt_capture := part_type
	card.pressed.connect(func():
		part_selected.emit(pt_capture)
		close()
	)
	_piece_grid.add_child(card)
