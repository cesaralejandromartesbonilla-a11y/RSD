## shortcuts_dialog.gd
## Panel de Ayuda y Guía Completa de Controles / Atajos de Teclado para RSD.
## Se activa y desactiva mediante la tecla [F1] o botón en el HUD.

class_name ShortcutsDialog
extends CanvasLayer

signal dialog_closed()

var _panel: PanelContainer
var _simple_container: VBoxContainer
var _full_container: HBoxContainer
var _chk_full: CheckBox
var _current_ctx: String = "build"

func _ready() -> void:
	layer = 25
	visible = false
	_build_ui()

func toggle_dialog() -> bool:
	if visible:
		close()
		return false
	else:
		open()
		return true

func open() -> void:
	visible = true

func close() -> void:
	visible = false
	dialog_closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_F1 or ke.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(460, 270)
	_panel.offset_left = -230.0
	_panel.offset_top = -135.0
	_panel.offset_right = 230.0
	_panel.offset_bottom = 135.0

	var style_p := StyleBoxFlat.new()
	style_p.bg_color = Color(0.07, 0.08, 0.11, 0.97)
	style_p.border_color = Color(0.3, 0.6, 0.9, 0.85)
	style_p.set_border_width_all(2)
	style_p.set_corner_radius_all(8)
	style_p.shadow_size = 14
	style_p.shadow_color = Color(0, 0, 0, 0.65)
	_panel.add_theme_stylebox_override("panel", style_p)
	root.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_panel.add_child(margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(main_vbox)

	# ── Header ────────────────────────────────────────────────────────────────
	var header := HBoxContainer.new()
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "⌨️ GUÍA DE ATAJOS Y CONTROLES DEL TALLER"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
	header.add_child(title)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)

	_chk_full = CheckBox.new()
	_chk_full.text = "F1 completo"
	_chk_full.focus_mode = Control.FOCUS_NONE
	_chk_full.button_pressed = false
	_chk_full.toggled.connect(_on_full_toggled)
	header.add_child(_chk_full)

	var close_btn := Button.new()
	close_btn.text = "✖ [F1 / Esc]"
	close_btn.custom_minimum_size = Vector2(85, 26)
	close_btn.add_theme_font_size_override("font_size", 11)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	main_vbox.add_child(HSeparator.new())

	# ── Vista Simple Contextual (por defecto) ─────────────────────────────────
	_simple_container = VBoxContainer.new()
	_simple_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_simple_container.add_theme_constant_override("separation", 6)
	main_vbox.add_child(_simple_container)
	_rebuild_simple_context()

	# ── Vista Completa (3 Columnas, activada con checkbox) ────────────────────
	var cols_hbox := HBoxContainer.new()
	cols_hbox.visible = false
	_full_container = cols_hbox
	cols_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols_hbox.add_theme_constant_override("separation", 20)
	main_vbox.add_child(cols_hbox)

	# Columna 1: Construcción & Orientación
	var col1 := VBoxContainer.new()
	col1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col1.add_theme_constant_override("separation", 6)
	cols_hbox.add_child(col1)

	_add_section_header(col1, "🧱 CONSTRUCCIÓN & PIEZAS", Color(0.35, 0.75, 1.0))
	_add_shortcut_entry(col1, "1..0", "Hotbar Piezas Rápidas (1..0)")
	_add_shortcut_entry(col1, "Clic Izquierdo", "Colocar Pieza / Modificar")
	_add_shortcut_entry(col1, "Clic Derecho", "Borrar Pieza bajo cursor")
	_add_shortcut_entry(col1, "Mantener R", "Rueda Radial 6 Orientaciones")
	_add_shortcut_entry(col1, "Q / Tap R", "Girar Pieza 90° (Roll)")
	_add_shortcut_entry(col1, "Shift + Snap", "Paso fino micro-voxeles")
	_add_shortcut_entry(col1, "Z / X o [ / ]", "Longitud de eje activo")

	cols_hbox.add_child(VSeparator.new())

	# Columna 2: Taller & Herramientas
	var col2 := VBoxContainer.new()
	col2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col2.add_theme_constant_override("separation", 6)
	cols_hbox.add_child(col2)

	_add_section_header(col2, "🛠️ TALLER & HERRAMIENTAS", Color(0.95, 0.75, 0.25))
	_add_shortcut_entry(col2, "G", "Alternar Barra (Piezas ↔ Herramientas)")
	_add_shortcut_entry(col2, "M", "Modo Espejo (Simetría Bilateral X=0)")
	_add_shortcut_entry(col2, "B", "Herramienta Construir")
	_add_shortcut_entry(col2, "E", "Herramienta Extensor (Alargar/Escalar)")
	_add_shortcut_entry(col2, "C", "Herramienta Cincel (Recortar/Reducir)")
	_add_shortcut_entry(col2, "K", "Herramienta Cableado (Wiring)")
	_add_shortcut_entry(col2, "Alt + Z", "Deshacer última acción")
	_add_shortcut_entry(col2, "Alt + Y", "Rehacer acción")

	cols_hbox.add_child(VSeparator.new())

	# Columna 3: Cámara, Chequeos & Conducción
	var col3 := VBoxContainer.new()
	col3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col3.add_theme_constant_override("separation", 6)
	cols_hbox.add_child(col3)

	_add_section_header(col3, "🔬 CHEQUEOS & CONDUCCIÓN", Color(0.4, 0.95, 0.6))
	_add_shortcut_entry(col3, "WASD / Flechas", "Mover cámara por el taller")
	_add_shortcut_entry(col3, "F", "Recentrar cámara en vehículo")
	_add_shortcut_entry(col3, "X", "Panel de Chequeos & Transmisión")
	_add_shortcut_entry(col3, "V", "Túnel de Viento Virtual (Estelas 3D)")
	_add_shortcut_entry(col3, "Tab", "Catálogo Completo de Piezas")
	_add_shortcut_entry(col3, "Ctrl + S / L", "Guardar / Cargar Plano")
	_add_shortcut_entry(col3, "F5", "Alternar Taller / Editor Terreno")
	_add_shortcut_entry(col3, "Espacio", "Cambiar a Conducir / Construir")

	main_vbox.add_child(HSeparator.new())

	var footer := Label.new()
	footer.text = "Presiona [F1] o [Esc] en cualquier momento para cerrar esta guía."
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", Color(0.5, 0.55, 0.6))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_vbox.add_child(footer)

func set_context(ctx: String) -> void:
	_current_ctx = ctx
	_rebuild_simple_context()

func _rebuild_simple_context() -> void:
	if _simple_container == null:
		return
	for ch in _simple_container.get_children():
		ch.queue_free()
	match _current_ctx:
		"mold":
			_add_section_header(_simple_container, "📐 HERRAMIENTA: MOLDEAR", Color(0.25, 0.90, 0.50))
			_add_shortcut_entry(_simple_container, "🟢 Extensor (Clic Izq)", "Alargar eje / aumentar pieza")
			_add_shortcut_entry(_simple_container, "🟠 Cincel (Clic Der)", "Recortar / reducir pieza")
			_add_shortcut_entry(_simple_container, "M / 🪞 Espejo", "Activar simetría bilateral X=0")
			_add_shortcut_entry(_simple_container, "R / 🔄 Rotar", "Cambiar orientación de pieza")
			_add_shortcut_entry(_simple_container, "Alt + Z / Y", "Deshacer / Rehacer cambios")
		"link":
			_add_section_header(_simple_container, "🔗 HERRAMIENTA: ENLAZAR / CONFIG", Color(0.20, 0.85, 0.95))
			_add_shortcut_entry(_simple_container, "🔌 Cablear", "Conectar mangueras (fluido/bus) o mandos")
			_add_shortcut_entry(_simple_container, "⛓️ Cadena / Oruga", "Enlazar piñones o ruedas de oruga")
			_add_shortcut_entry(_simple_container, "⚙️ Config [C]", "Ajustar pistones, suspensión y tanque")
			_add_shortcut_entry(_simple_container, "Shift + Clic", "Designar Módulo Central (Cabina)")
		"inspect":
			_add_section_header(_simple_container, "🔬 HERRAMIENTA: INSPECCIÓN", Color(0.45, 0.70, 0.95))
			_add_shortcut_entry(_simple_container, "🌬️ Viento [V]", "Túnel de viento y estelas 3D")
			_add_shortcut_entry(_simple_container, "🎯 Centrar [F]", "Enfocar cámara en el vehículo")
			_add_shortcut_entry(_simple_container, "🔧 Chequeos [X]", "Inspeccionar peso, ejes y transmisión")
			_add_shortcut_entry(_simple_container, "WASD / Flechas", "Mover cámara por el taller")
		"drive":
			_add_section_header(_simple_container, "🏁 MODO CONDUCIR", Color(0.45, 0.95, 0.65))
			_add_shortcut_entry(_simple_container, "WASD / Flechas", "Acelerar, frenar y girar")
			_add_shortcut_entry(_simple_container, "Espacio (mantener)", "Freno de servicio / mano")
			_add_shortcut_entry(_simple_container, "Teclas Configuradas", "Activar pistones (por defecto Q / E)")
			_add_shortcut_entry(_simple_container, "Space / F5", "Volver al Taller o Terreno")
		_:
			_add_section_header(_simple_container, "🔨 HERRAMIENTA: CONSTRUIR", Color(0.35, 0.85, 1.0))
			_add_shortcut_entry(_simple_container, "Clic Izq / Der", "Colocar / Borrar bloque")
			_add_shortcut_entry(_simple_container, "R / Q", "Rotar dirección / giro 90° (mantener R = radial)")
			_add_shortcut_entry(_simple_container, "Tab / 2× Construir", "Abrir Catálogo completo")
			_add_shortcut_entry(_simple_container, "Botón Bloque ▾", "Elegir entre los últimos 9 bloques")
			_add_shortcut_entry(_simple_container, "Ctrl+S / Space", "Guardar plano / Probar vehículo")

func _on_full_toggled(enabled: bool) -> void:
	if _simple_container != null:
		_simple_container.visible = not enabled
	if _full_container != null:
		_full_container.visible = enabled
	if _panel != null:
		if enabled:
			_panel.custom_minimum_size = Vector2(680, 420)
			_panel.offset_left = -340.0
			_panel.offset_top = -210.0
			_panel.offset_right = 340.0
			_panel.offset_bottom = 210.0
		else:
			_panel.custom_minimum_size = Vector2(460, 270)
			_panel.offset_left = -230.0
			_panel.offset_top = -135.0
			_panel.offset_right = 230.0
			_panel.offset_bottom = 135.0

func _add_section_header(container: Control, text: String, col: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", col)
	container.add_child(l)

func _add_shortcut_entry(container: Control, key: String, desc: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	var k_lbl := Label.new()
	k_lbl.text = "[%s]" % key
	k_lbl.custom_minimum_size = Vector2(85, 0)
	k_lbl.add_theme_font_size_override("font_size", 10)
	k_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))

	var d_lbl := Label.new()
	d_lbl.text = desc
	d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_lbl.add_theme_font_size_override("font_size", 10)
	d_lbl.add_theme_color_override("font_color", Color(0.7, 0.72, 0.76))

	row.add_child(k_lbl)
	row.add_child(d_lbl)
	container.add_child(row)
