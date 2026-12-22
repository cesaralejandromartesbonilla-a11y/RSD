## main_menu.gd
## Menú principal de RSD (Opción A: overlay modular en SceneSetup).
## Separa claramente los dos modos de construcción (Vehículo vs Terreno y Vías)
## y centraliza el acceso rápido a Conducir y las opciones de simulación.

class_name MainMenu
extends CanvasLayer

signal vehicle_mode_requested()
signal terrain_mode_requested()
signal drive_mode_requested()
signal fuel_consumption_toggled(enabled: bool)
signal physics_mode_selected(mode: String)
signal game_feel_changed(settings: Dictionary)
signal quit_requested()

var _root: Control
var _chk_fuel: CheckBox
var _opt_physics: OptionButton
var _game_feel_panel: PanelContainer
var _game_feel_sliders: Dictionary = {}
var _game_feel_labels: Dictionary = {}

func _ready() -> void:
	layer = 30
	_build_ui()

func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	visible = false

func set_fuel_consumption_enabled(enabled: bool) -> void:
	if _chk_fuel != null:
		_chk_fuel.set_pressed_no_signal(enabled)

func set_physics_mode(mode: String) -> void:
	if _opt_physics != null:
		_opt_physics.select(1 if mode == "arcade" else 0)

## Aplica los ajustes de game feel a los sliders sin reemitir la señal.
func set_game_feel(settings: Dictionary) -> void:
	for key in ["steer_sensitivity", "air_control", "suspension_stiffness"]:
		var slider: HSlider = _game_feel_sliders.get(key, null)
		if slider == null:
			continue
		slider.set_value_no_signal(float(settings.get(key, slider.value)))
		_update_game_feel_label(key, slider.value)

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "MainMenuRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Fondo translúcido para dejar respirar la escena 3D detrás
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.05, 0.09, 0.72)
	_root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var outer := VBoxContainer.new()
	outer.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_theme_constant_override("separation", 24)
	outer.custom_minimum_size = Vector2(760, 0)
	center.add_child(outer)

	# Encabezado
	var header := VBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 6)
	outer.add_child(header)

	var title := Label.new()
	title.text = "RSD — Road Screw Drivers"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	header.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Elige el modo de construcción para empezar"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.66, 0.75, 0.88))
	header.add_child(subtitle)

	# Tarjetas principales: los 2 modos de construcción separados
	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 20)
	outer.add_child(cards)

	var vehicle_card := _create_mode_card(
		"🚗",
		"Taller de Vehículos",
		"Construye chasis, motores modulares,\nengranajes, cadenas, mangueras y suspensiones.",
		"Entrar al Taller",
		Color(0.18, 0.52, 0.88),
		func() -> void: vehicle_mode_requested.emit()
	)
	cards.add_child(vehicle_card)

	var terrain_card := _create_mode_card(
		"🗺️",
		"Editor de Terreno y Vías",
		"Esculpe relieve Voxel, pinta biomas,\ntraza carreteras V3, puentes, túneles y metas.",
		"Entrar al Editor",
		Color(0.20, 0.70, 0.45),
		func() -> void: terrain_mode_requested.emit()
	)
	cards.add_child(terrain_card)

	# Fila secundaria: acceso rápido a Conducir
	var drive_row := HBoxContainer.new()
	drive_row.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(drive_row)

	var btn_drive := _create_pill_button(
		"🏁 Probar en Pista (Conducir)",
		Color(0.92, 0.55, 0.15),
		Vector2(280, 42)
	)
	btn_drive.pressed.connect(func() -> void: drive_mode_requested.emit())
	drive_row.add_child(btn_drive)

	# Barra inferior de opciones / futura rama Arcade
	var options_panel := PanelContainer.new()
	var opt_style := StyleBoxFlat.new()
	opt_style.bg_color = Color(0.06, 0.08, 0.12, 0.88)
	opt_style.border_color = Color(0.22, 0.30, 0.42, 0.75)
	opt_style.set_border_width_all(1)
	opt_style.set_corner_radius_all(14)
	opt_style.content_margin_left = 18.0
	opt_style.content_margin_right = 18.0
	opt_style.content_margin_top = 10.0
	opt_style.content_margin_bottom = 10.0
	options_panel.add_theme_stylebox_override("panel", opt_style)
	outer.add_child(options_panel)

	var opt_row := HBoxContainer.new()
	opt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	opt_row.add_theme_constant_override("separation", 18)
	options_panel.add_child(opt_row)

	var phys_label := Label.new()
	phys_label.text = "⚙️ Física:"
	phys_label.add_theme_font_size_override("font_size", 13)
	phys_label.add_theme_color_override("font_color", Color(0.68, 0.76, 0.88))
	opt_row.add_child(phys_label)

	_opt_physics = OptionButton.new()
	_opt_physics.focus_mode = Control.FOCUS_NONE
	_opt_physics.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_opt_physics.add_item("Simulación (Joints)", 0)
	_opt_physics.add_item("Arcade (Trailmakers)", 1)
	_opt_physics.select(0)
	_opt_physics.item_selected.connect(func(idx: int) -> void:
		physics_mode_selected.emit("arcade" if idx == 1 else "sim")
	)
	opt_row.add_child(_opt_physics)

	var vsep := VSeparator.new()
	opt_row.add_child(vsep)

	_chk_fuel = CheckBox.new()
	_chk_fuel.text = "⛽ Consumo de combustible"
	_chk_fuel.focus_mode = Control.FOCUS_NONE
	_chk_fuel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_chk_fuel.toggled.connect(func(pressed: bool) -> void:
		fuel_consumption_toggled.emit(pressed)
	)
	opt_row.add_child(_chk_fuel)

	var vsep2 := VSeparator.new()
	opt_row.add_child(vsep2)

	var btn_feel := Button.new()
	btn_feel.text = "🎛️ Game Feel"
	btn_feel.focus_mode = Control.FOCUS_NONE
	btn_feel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_feel.custom_minimum_size = Vector2(120, 30)
	btn_feel.tooltip_text = "Sensibilidad de dirección, control aéreo y rigidez de suspensión (Arcade)"
	btn_feel.pressed.connect(_toggle_game_feel_panel)
	opt_row.add_child(btn_feel)

	var vsep3 := VSeparator.new()
	opt_row.add_child(vsep3)

	var btn_quit := Button.new()
	btn_quit.text = "Salir"
	btn_quit.focus_mode = Control.FOCUS_NONE
	btn_quit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_quit.custom_minimum_size = Vector2(84, 30)
	btn_quit.pressed.connect(func() -> void: quit_requested.emit())
	opt_row.add_child(btn_quit)

	# ── Panel de ajustes rápidos de game feel (Arcade A4) ──────────────────
	_game_feel_panel = PanelContainer.new()
	_game_feel_panel.name = "GameFeelPanel"
	_game_feel_panel.visible = false
	var gf_style := StyleBoxFlat.new()
	gf_style.bg_color = Color(0.05, 0.07, 0.11, 0.94)
	gf_style.border_color = Color(0.30, 0.42, 0.58, 0.8)
	gf_style.set_border_width_all(1)
	gf_style.set_corner_radius_all(12)
	gf_style.content_margin_left = 20.0
	gf_style.content_margin_right = 20.0
	gf_style.content_margin_top = 10.0
	gf_style.content_margin_bottom = 10.0
	_game_feel_panel.add_theme_stylebox_override("panel", gf_style)
	outer.add_child(_game_feel_panel)

	var gf_box := VBoxContainer.new()
	gf_box.add_theme_constant_override("separation", 6)
	_game_feel_panel.add_child(gf_box)

	var gf_title := Label.new()
	gf_title.text = "🎛️ Game Feel (Modo Arcade)"
	gf_title.add_theme_font_size_override("font_size", 14)
	gf_title.add_theme_color_override("font_color", Color(0.82, 0.90, 1.0))
	gf_box.add_child(gf_title)

	_add_game_feel_slider(gf_box, "steer_sensitivity", "Dirección", 0.5, 1.5, 0.05)
	_add_game_feel_slider(gf_box, "air_control", "Control aéreo", 0.0, 2.0, 0.05)
	_add_game_feel_slider(gf_box, "suspension_stiffness", "Suspensión", 0.6, 1.6, 0.05)

func _add_game_feel_slider(parent: VBoxContainer, key: String, label_text: String, min_v: float, max_v: float, step: float) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(120, 0)
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.70, 0.78, 0.90))
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.value = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(220, 0)
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)

	var value_lbl := Label.new()
	value_lbl.custom_minimum_size = Vector2(48, 0)
	value_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_lbl.add_theme_font_size_override("font_size", 13)
	value_lbl.add_theme_color_override("font_color", Color(0.55, 0.90, 0.72))
	row.add_child(value_lbl)

	_game_feel_sliders[key] = slider
	_game_feel_labels[key] = value_lbl
	slider.value_changed.connect(func(v: float) -> void:
		_update_game_feel_label(key, v)
		_emit_game_feel()
	)
	_update_game_feel_label(key, slider.value)

func _update_game_feel_label(key: String, value: float) -> void:
	var lbl: Label = _game_feel_labels.get(key, null)
	if lbl != null:
		lbl.text = "%.2f" % value

func _emit_game_feel() -> void:
	var settings := {}
	for key in _game_feel_sliders:
		var slider: HSlider = _game_feel_sliders[key]
		settings[key] = slider.value
	game_feel_changed.emit(settings)

func _toggle_game_feel_panel() -> void:
	if _game_feel_panel != null:
		_game_feel_panel.visible = not _game_feel_panel.visible

func _create_mode_card(
	icon_text: String,
	title_text: String,
	desc_text: String,
	cta_text: String,
	accent: Color,
	on_click: Callable
) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(350, 220)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.10, 0.15, 0.94)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.65)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_top = 20.0
	sb.content_margin_bottom = 20.0
	card.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	var icon := Label.new()
	icon.text = icon_text
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.add_theme_font_size_override("font_size", 42)
	vbox.add_child(icon)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(title)

	var desc := Label.new()
	desc.text = desc_text
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.72, 0.79, 0.89))
	vbox.add_child(desc)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var btn := _create_pill_button(cta_text, accent, Vector2(0, 38))
	btn.pressed.connect(on_click)
	vbox.add_child(btn)

	return card

func _create_pill_button(text: String, bg: Color, min_size: Vector2) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = min_size

	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.set_corner_radius_all(12)
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.14)
	hover.border_color = Color(1, 1, 1, 0.85)
	hover.set_border_width_all(1)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", normal)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_font_size_override("font_size", 14)
	return btn
