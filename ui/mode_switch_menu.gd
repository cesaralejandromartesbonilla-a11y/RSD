## mode_switch_menu.gd
## Menú selector de modos de juego en RSD:
## - Modo 0: Taller de Construcción de Vehículos (BUILD)
## - Modo 4: Editor de Terreno y Carreteras (BUILD_TERRAIN)
## - Modo 2: Simulación de Conducción (DRIVE)

class_name ModeSwitchMenu
extends CanvasLayer

signal mode_selected(target_mode: int)
signal fuel_consumption_toggled(enabled: bool)
signal main_menu_requested()

# Modos correspondientes a SceneSetup.GameState
const MODE_VEHICLE: int = 0
const MODE_DRIVE: int = 2
const MODE_TERRAIN: int = 4

var _active_mode: int = MODE_VEHICLE

var _panel: PanelContainer
var _btn_vehicle: Button
var _btn_terrain: Button
var _btn_drive: Button
var _chk_fuel: CheckBox
var _buttons: Dictionary = {}

func _ready() -> void:
	layer = 15  # Por encima del HUD normal
	_build_ui()
	set_active_mode(_active_mode)

func _build_ui() -> void:
	var root := Control.new()
	root.name = "ModeSwitchRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Contenedor centrado en la parte superior
	var top_margin := MarginContainer.new()
	top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_margin.add_theme_constant_override("margin_top", 12)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_margin)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "ModeSwitchPanel"

	# Estilo del panel exterior tipo píldora oscura
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.06, 0.08, 0.12, 0.90)
	panel_style.border_color = Color(0.25, 0.35, 0.50, 0.85)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(18)
	panel_style.content_margin_left = 6.0
	panel_style.content_margin_right = 6.0
	panel_style.content_margin_top = 4.0
	panel_style.content_margin_bottom = 4.0
	_panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	_panel.add_child(hbox)

	var btn_menu := Button.new()
	btn_menu.name = "MainMenuButton"
	btn_menu.text = "⬅ Menú"
	btn_menu.tooltip_text = "Volver al menú principal"
	btn_menu.focus_mode = Control.FOCUS_NONE
	btn_menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_menu.custom_minimum_size = Vector2(84, 32)
	btn_menu.pressed.connect(func() -> void: main_menu_requested.emit())
	_apply_button_style(btn_menu, false, -1)
	hbox.add_child(btn_menu)

	var vsep_menu := VSeparator.new()
	hbox.add_child(vsep_menu)

	_btn_vehicle = _create_mode_button("🚗 Vehículo", MODE_VEHICLE, "Modo Taller: Construcción de vehículos por micro-voxeles")
	_btn_terrain = _create_mode_button("🗺️ Terreno", MODE_TERRAIN, "Modo Editor de Mapas: Trazado de carreteras y relieve (F5)")
	_btn_drive = _create_mode_button("🏁 Conducir", MODE_DRIVE, "Modo Conducción: Probar el vehículo en el terreno activo")

	hbox.add_child(_btn_vehicle)
	hbox.add_child(_btn_terrain)
	hbox.add_child(_btn_drive)

	var vsep := VSeparator.new()
	hbox.add_child(vsep)

	_chk_fuel = CheckBox.new()
	_chk_fuel.name = "FuelConsumptionCheckBox"
	_chk_fuel.text = "⛽ Consumo de combustible"
	_chk_fuel.tooltip_text = "Activar/desactivar el consumo real de combustible en motores de combustión"
	_chk_fuel.focus_mode = Control.FOCUS_NONE
	_chk_fuel.button_pressed = false
	_chk_fuel.toggled.connect(func(pressed: bool) -> void:
		fuel_consumption_toggled.emit(pressed)
	)
	hbox.add_child(_chk_fuel)

	_buttons[MODE_VEHICLE] = _btn_vehicle
	_buttons[MODE_TERRAIN] = _btn_terrain
	_buttons[MODE_DRIVE] = _btn_drive

func _create_mode_button(text: String, mode: int, tooltip: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.tooltip_text = tooltip
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = Vector2(115, 32)
	btn.pressed.connect(func():
		_on_button_pressed(mode)
	)
	return btn

func _on_button_pressed(mode: int) -> void:
	set_active_mode(mode)
	mode_selected.emit(mode)

func set_active_mode(mode: int) -> void:
	_active_mode = mode
	for m in _buttons:
		var btn: Button = _buttons[m]
		var is_active: bool = (m == mode)
		_apply_button_style(btn, is_active, m)

func get_active_mode() -> int:
	return _active_mode

func is_fuel_consumption_enabled() -> bool:
	return _chk_fuel != null and _chk_fuel.button_pressed

func set_fuel_consumption_enabled(enabled: bool) -> void:
	if _chk_fuel != null:
		_chk_fuel.set_pressed_no_signal(enabled)

func toggle_build_modes() -> void:
	if _active_mode == MODE_VEHICLE:
		_on_button_pressed(MODE_TERRAIN)
	elif _active_mode == MODE_TERRAIN:
		_on_button_pressed(MODE_VEHICLE)
	else:
		_on_button_pressed(MODE_VEHICLE)

func _apply_button_style(btn: Button, is_active: bool, mode: int) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0

	if is_active:
		var active_col := Color(0.18, 0.52, 0.88, 0.95)
		if mode == MODE_TERRAIN:
			active_col = Color(0.20, 0.70, 0.45, 0.95) # Verde esmeralda para terreno
		elif mode == MODE_DRIVE:
			active_col = Color(0.92, 0.55, 0.15, 0.95) # Naranja ámbar para conducción

		sb.bg_color = active_col
		sb.border_color = Color(1.0, 1.0, 1.0, 0.9)
		sb.set_border_width_all(1)
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
	else:
		sb.bg_color = Color(0.10, 0.12, 0.16, 0.75)
		sb.border_color = Color(0.20, 0.25, 0.32, 0.6)
		sb.set_border_width_all(1)
		btn.add_theme_color_override("font_color", Color(0.72, 0.76, 0.82))
		btn.add_theme_color_override("font_hover_color", Color(0.95, 0.95, 0.95))

	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("disabled", sb)
