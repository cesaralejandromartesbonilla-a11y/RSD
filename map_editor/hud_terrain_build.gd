## hud_terrain_build.gd
## HUD inferior y panel de herramientas + vista previa interactiva para el Editor de Terreno (RSD)

class_name HudTerrainBuild
extends CanvasLayer

signal tool_selected(tool_idx: int)
signal generate_requested()
signal save_map_requested()
signal load_map_requested()
signal sculpt_mode_toggled()
signal brush_radius_changed(delta: float)
signal ore_type_cycled()
signal road_finish_requested()
signal road_undo_requested()
signal road_clear_requested()
signal clear_terrain_requested()

const TOOLS: Array[Dictionary] = [
	{ "name": "⛰️ Pincel Relieve", "desc": "Eleva o hunde la cota del terreno con suavizado", "color": Color(0.20, 0.65, 0.40) },
	{ "name": "🛣️ Road Tool",      "desc": "Clic en mapa para trazar carretera con inercia R>=25m", "color": Color(0.20, 0.55, 0.90) },
	{ "name": "💎 Vetas Minerales", "desc": "Clic en terreno para colocar yacimientos de mena", "color": Color(0.85, 0.60, 0.15) },
	{ "name": "🎲 Generar Mapa",    "desc": "Genera mundo procedural 5x5 chunks con FastNoiseLite", "color": Color(0.70, 0.35, 0.85) },
]

var _active_tool_idx: int = 1
var _tool_buttons: Array[Button] = []
var _info_label: Label
var _preview_label: Label
var _context_hbox: HBoxContainer
var _bar_root: Control

# Estado visual reflejado en la barra contextual
var _sculpt_lowering: bool = false
var _brush_radius: float = 8.0
var _ore_label: String = "Hierro"

func _ready() -> void:
	layer = 10
	_build_ui()
	select_tool(_active_tool_idx)

func _build_ui() -> void:
	_bar_root = Control.new()
	_bar_root.name = "TerrainHudRoot"
	_bar_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_root)

	var bottom_panel := PanelContainer.new()
	bottom_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_panel.custom_minimum_size = Vector2(0, 126)
	bottom_panel.offset_top = -126.0

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.06, 0.08, 0.12, 0.92)
	panel_sb.border_color = Color(0.20, 0.65, 0.45, 0.85)
	panel_sb.border_width_top = 2
	panel_sb.content_margin_left = 14.0
	panel_sb.content_margin_right = 14.0
	panel_sb.content_margin_top = 6.0
	panel_sb.content_margin_bottom = 6.0
	bottom_panel.add_theme_stylebox_override("panel", panel_sb)
	_bar_root.add_child(bottom_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	bottom_panel.add_child(vbox)

	# Fila 0: Barra de Vista Previa Contextual + Controles Rápidos de la herramienta activa
	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 10)
	preview_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(preview_row)

	_preview_label = Label.new()
	_preview_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.78))
	preview_row.add_child(_preview_label)

	_context_hbox = HBoxContainer.new()
	_context_hbox.add_theme_constant_override("separation", 6)
	preview_row.add_child(_context_hbox)

	# Fila 1: Botones principales de herramientas [1..4] + Guardar/Cargar
	var tools_hbox := HBoxContainer.new()
	tools_hbox.add_theme_constant_override("separation", 8)
	tools_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(tools_hbox)

	for i in range(TOOLS.size()):
		var t_info: Dictionary = TOOLS[i]
		var btn := Button.new()
		btn.text = "[%d] %s" % [i + 1, t_info["name"]]
		btn.tooltip_text = t_info["desc"]
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.custom_minimum_size = Vector2(165, 32)
		var tool_idx: int = i
		btn.pressed.connect(func(): select_tool(tool_idx))
		tools_hbox.add_child(btn)
		_tool_buttons.append(btn)

	var btn_save := _make_aux_btn("💾 Guardar", func(): save_map_requested.emit())
	tools_hbox.add_child(btn_save)
	var btn_load := _make_aux_btn("📂 Cargar", func(): load_map_requested.emit())
	tools_hbox.add_child(btn_load)

	# Fila 2: Telemetría y atajos
	_info_label = Label.new()
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.add_theme_color_override("font_color", Color(0.75, 0.82, 0.88))
	_info_label.text = "WASD: Paneo | Q/E: Altura | Clic Der: Rotar cámara | [1..4]: Herramientas | [F5]: Taller"
	vbox.add_child(_info_label)

func _make_aux_btn(title: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(88, 30)
	b.pressed.connect(cb)
	return b

func select_tool(idx: int) -> void:
	if idx < 0 or idx >= TOOLS.size():
		return
	_active_tool_idx = idx
	for i in range(_tool_buttons.size()):
		var btn: Button = _tool_buttons[i]
		var is_active: bool = (i == idx)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 10.0; sb.content_margin_right = 10.0
		if is_active:
			sb.bg_color = TOOLS[i]["color"]
			sb.border_color = Color.WHITE
			sb.set_border_width_all(1)
			btn.add_theme_color_override("font_color", Color.WHITE)
		else:
			sb.bg_color = Color(0.12, 0.15, 0.20, 0.85)
			sb.border_color = Color(0.25, 0.30, 0.38, 0.70)
			sb.set_border_width_all(1)
			btn.add_theme_color_override("font_color", Color(0.70, 0.75, 0.80))
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)

	_rebuild_context_bar()
	tool_selected.emit(idx)
	if idx == 3:
		generate_requested.emit()

func update_preview_state(sculpt_lowering: bool, radius: float, ore_name: String) -> void:
	_sculpt_lowering = sculpt_lowering
	_brush_radius = radius
	_ore_label = ore_name
	_rebuild_context_bar()

func _rebuild_context_bar() -> void:
	if _context_hbox == null or _preview_label == null:
		return
	for ch in _context_hbox.get_children():
		_context_hbox.remove_child(ch)
		ch.queue_free()

	match _active_tool_idx:
		0:
			var mode_str := "⬇ Hundir" if _sculpt_lowering else "⬆ Elevar"
			_preview_label.text = "👁️ Vista Previa: Anillo 3D sobre el suelo [%s | Radio: %.0fm] — Clic Izq: Esculpir | Shift+Clic: Invertir" % [mode_str, _brush_radius]
			_context_hbox.add_child(_make_aux_btn(mode_str, func(): sculpt_mode_toggled.emit()))
			_context_hbox.add_child(_make_aux_btn("Radio -", func(): brush_radius_changed.emit(-2.0)))
			_context_hbox.add_child(_make_aux_btn("Radio +", func(): brush_radius_changed.emit(2.0)))
		1:
			_preview_label.text = "👁️ Vista Previa: Trazado curvo dinámico (Azul=OK R>=25m | Ámbar=Suavizado) — Clic Izq: Poner Nodo | Backspace: Deshacer"
			_context_hbox.add_child(_make_aux_btn("↩ Deshacer", func(): road_undo_requested.emit()))
			_context_hbox.add_child(_make_aux_btn("✅ Nueva Vía", func(): road_finish_requested.emit()))
			_context_hbox.add_child(_make_aux_btn("🧹 Limpiar Vías", func(): road_clear_requested.emit()))
		2:
			_preview_label.text = "👁️ Vista Previa: Fantasma de cristal 3D [%s] (Verde=Válido | Rojo=En vía) — Clic Izq: Colocar Veta" % _ore_label
			_context_hbox.add_child(_make_aux_btn("💎 Mena: %s" % _ore_label, func(): ore_type_cycled.emit()))
		3:
			_preview_label.text = "👁️ Vista Previa: Relieve 5x5 chunks (320x320m) con FastNoiseLite, terraplén vial y vetas minerales"
			_context_hbox.add_child(_make_aux_btn("🎲 Regenerar", func(): generate_requested.emit()))
			_context_hbox.add_child(_make_aux_btn("🧹 Limpiar Todo", func(): clear_terrain_requested.emit()))

func set_info_text(txt: String) -> void:
	if _info_label:
		_info_label.text = txt
