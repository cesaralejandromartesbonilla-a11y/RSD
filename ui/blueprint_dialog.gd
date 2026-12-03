## blueprint_dialog.gd
## Diálogo modal de Guardado y Carga de Planos (Blueprints) para RSD.
## Permite guardar el vehículo actual, cargar planos existentes (incluyendo presets),
## y borrar planos antiguos.
## Atajos: Ctrl+S (Guardar), Ctrl+L (Cargar), Ctrl+N (Nuevo), Esc (Cerrar).

class_name BlueprintDialog
extends CanvasLayer

signal blueprint_saved(name: String)
signal blueprint_loaded(name: String)
signal vehicle_cleared()
signal dialog_closed()

const BlueprintManager = preload("res://core/blueprint_manager.gd")

var _overlay: ColorRect
var _tab_container: TabContainer
var _save_name_input: LineEdit
var _save_status_label: Label
var _load_scroll: ScrollContainer
var _load_vbox: VBoxContainer
var _toast_label: Label

var _build_mode_node: Node = null

func _ready() -> void:
	layer = 15   # encima de todo incluyendo catálogo
	_build_ui()
	visible = false

func set_build_mode_node(bm: Node) -> void:
	_build_mode_node = bm

func open_save() -> void:
	visible = true
	if _build_mode_node:
		_build_mode_node.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tab_container.current_tab = 0
	_save_name_input.grab_focus()
	_update_save_preview()

func open_load() -> void:
	visible = true
	if _build_mode_node:
		_build_mode_node.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tab_container.current_tab = 1
	_refresh_load_list()

func close() -> void:
	visible = false
	if _build_mode_node:
		_build_mode_node.process_mode = Node.PROCESS_MODE_INHERIT
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	dialog_closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

# ─── Construcción de Interfaz ──────────────────────────────────────────────────
func _build_ui() -> void:
	# Fondo oscurecido
	_overlay = ColorRect.new()
	_overlay.color = Color(0.0, 0.0, 0.0, 0.75)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	# Panel central
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(580, 480)
	panel.offset_left   = -290.0
	panel.offset_right  =  290.0
	panel.offset_top    = -240.0
	panel.offset_bottom =  240.0

	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color(0.09, 0.10, 0.14, 0.98)
	p_style.border_color = Color(0.25, 0.45, 0.75)
	p_style.set_border_width_all(2)
	p_style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", p_style)
	add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.offset_left   = 16.0
	main_vbox.offset_right  = -16.0
	main_vbox.offset_top    = 14.0
	main_vbox.offset_bottom = -14.0
	main_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(main_vbox)

	# Header con título y botón de cierre
	var header := HBoxContainer.new()
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "📦 PLANOS DE VEHÍCULOS (BLUEPRINTS)"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	header.add_child(title)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(30, 26)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	# Tab Container: [GUARDAR] [CARGAR]
	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(_tab_container)

	_build_save_tab()
	_build_load_tab()

	# Toast / Barra de estado inferior
	_toast_label = Label.new()
	_toast_label.text = "[Ctrl+S] Guardar  |  [Ctrl+L] Cargar  |  [Ctrl+N] Nuevo  |  [Esc] Salir"
	_toast_label.add_theme_font_size_override("font_size", 11)
	_toast_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.55))
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_vbox.add_child(_toast_label)

# ─── Pestaña 1: Guardar ────────────────────────────────────────────────────────
func _build_save_tab() -> void:
	var vbox := VBoxContainer.new()
	vbox.name = "💾 Guardar Plano"
	vbox.add_theme_constant_override("separation", 12)
	_tab_container.add_child(vbox)

	var lbl_prompt := Label.new()
	lbl_prompt.text = "Ingresa un nombre para guardar el diseño de tu vehículo:"
	lbl_prompt.add_theme_font_size_override("font_size", 13)
	vbox.add_child(lbl_prompt)

	_save_name_input = LineEdit.new()
	_save_name_input.placeholder_text = "Ej: Mi_Coche_Reductor_3_1"
	_save_name_input.custom_minimum_size = Vector2(0, 36)
	_save_name_input.text_submitted.connect(func(_t): _on_save_pressed())
	vbox.add_child(_save_name_input)

	_save_status_label = Label.new()
	_save_status_label.text = "Resumen: 0 piezas"
	_save_status_label.add_theme_font_size_override("font_size", 12)
	_save_status_label.add_theme_color_override("font_color", Color(0.7, 0.85, 0.7))
	vbox.add_child(_save_status_label)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(sp)

	var btn_hbox := HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_hbox)

	var save_btn := Button.new()
	save_btn.text = "💾 Guardar en Disco"
	save_btn.custom_minimum_size = Vector2(160, 38)
	save_btn.pressed.connect(_on_save_pressed)
	btn_hbox.add_child(save_btn)

func _update_save_preview() -> void:
	var count: int = VehicleGraph.part_count()
	var weight: float = VehicleGraph.total_weight
	if count == 0:
		_save_status_label.text = "⚠️ El vehículo está vacío. Coloca piezas antes de guardar."
		_save_status_label.add_theme_color_override("font_color", Color(0.9, 0.4, 0.3))
	else:
		_save_status_label.text = "Vehículo actual: %d piezas | Peso: %.1f kg" % [count, weight]
		_save_status_label.add_theme_color_override("font_color", Color(0.4, 0.85, 0.4))
	if _save_name_input.text.is_empty():
		_save_name_input.text = "Vehiculo_%d" % (int(Time.get_unix_time_from_system()) % 1000)

func _on_save_pressed() -> void:
	var name_text := _save_name_input.text.strip_edges()
	if name_text.is_empty():
		_toast("⚠️ Escribe un nombre para el plano")
		return
	if VehicleGraph.part_count() == 0:
		_toast("⚠️ No puedes guardar un vehículo vacío")
		return

	var ok: bool = BlueprintManager.save_blueprint(name_text, VehicleGraph)
	if ok:
		_toast("✅ Plano guardado: '%s'" % name_text)
		blueprint_saved.emit(name_text)
		close()
	else:
		_toast("❌ Error al guardar el archivo")

# ─── Pestaña 2: Cargar ─────────────────────────────────────────────────────────
func _build_load_tab() -> void:
	var vbox := VBoxContainer.new()
	vbox.name = "📂 Cargar Plano"
	vbox.add_theme_constant_override("separation", 8)
	_tab_container.add_child(vbox)

	var top_hbox := HBoxContainer.new()
	vbox.add_child(top_hbox)

	var refresh_btn := Button.new()
	refresh_btn.text = "🔄 Refrescar Lista"
	refresh_btn.pressed.connect(_refresh_load_list)
	top_hbox.add_child(refresh_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(sp)

	var clear_btn := Button.new()
	clear_btn.text = "✨ Nuevo Vehículo Vacío"
	var style_c := StyleBoxFlat.new()
	style_c.bg_color = Color(0.4, 0.15, 0.15)
	style_c.border_color = Color(0.8, 0.3, 0.3)
	style_c.set_border_width_all(1)
	style_c.set_corner_radius_all(4)
	clear_btn.add_theme_stylebox_override("normal", style_c)
	clear_btn.pressed.connect(func():
		VehicleGraph.clear()
		vehicle_cleared.emit()
		_toast("✨ Vehículo vaciado")
		close()
	)
	top_hbox.add_child(clear_btn)

	_load_scroll = ScrollContainer.new()
	_load_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_load_scroll)

	_load_vbox = VBoxContainer.new()
	_load_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_vbox.add_theme_constant_override("separation", 6)
	_load_scroll.add_child(_load_vbox)

func _refresh_load_list() -> void:
	for child in _load_vbox.get_children():
		child.queue_free()

	var list: Array[BlueprintManager.BlueprintMeta] = BlueprintManager.list_blueprints()
	if list.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No hay planos guardados en user://blueprints."
		empty_lbl.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
		_load_vbox.add_child(empty_lbl)
		return

	for meta in list:
		_add_blueprint_card(meta)

func _add_blueprint_card(meta: BlueprintManager.BlueprintMeta) -> void:
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.19, 0.9)
	style.border_color = Color(0.3, 0.4, 0.55) if not meta.is_preset else Color(0.6, 0.45, 0.15)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.offset_left   = 10.0
	hbox.offset_right  = -10.0
	hbox.offset_top    = 8.0
	hbox.offset_bottom = -8.0
	hbox.add_theme_constant_override("separation", 10)
	card.add_child(hbox)

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 2)
	hbox.add_child(info_col)

	var name_lbl := Label.new()
	name_lbl.text = meta.name
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	info_col.add_child(name_lbl)

	var details_lbl := Label.new()
	details_lbl.text = "%d Piezas  |  %.1f kg  |  %s" % [meta.part_count, meta.total_weight, meta.powertrain_summary]
	details_lbl.add_theme_font_size_override("font_size", 11)
	details_lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	info_col.add_child(details_lbl)

	# Botón Cargar
	var load_btn := Button.new()
	load_btn.text = "🚀 Cargar"
	load_btn.custom_minimum_size = Vector2(85, 32)
	var meta_capture := meta
	load_btn.pressed.connect(func():
		var ok: bool = BlueprintManager.load_blueprint(meta_capture.file_path, VehicleGraph)
		if ok:
			_toast("✅ Vehículo cargado: '%s'" % meta_capture.name)
			blueprint_loaded.emit(meta_capture.name)
			close()
		else:
			_toast("❌ Error al cargar vehículo")
	)
	hbox.add_child(load_btn)

	# Botón Borrar (solo para blueprints de usuario, no presets)
	if not meta.is_preset:
		var del_btn := Button.new()
		del_btn.text = "🗑️"
		del_btn.custom_minimum_size = Vector2(32, 32)
		del_btn.pressed.connect(func():
			BlueprintManager.delete_blueprint(meta_capture.name)
			_refresh_load_list()
		)
		hbox.add_child(del_btn)

	_load_vbox.add_child(card)

func _toast(msg: String) -> void:
	if _toast_label:
		_toast_label.text = msg
		_toast_label.add_theme_color_override("font_color", Color(0.2, 0.9, 1.0))
