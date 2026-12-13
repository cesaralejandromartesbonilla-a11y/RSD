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
signal voxel_brush_selected(mode_idx: int)
signal voxel_mode_toggled()
signal structure_mode_toggled()
signal structure_preset_selected(idx: int)
signal structure_rotate_requested()
signal structure_demolish_toggled()
signal structure_snap_toggled()
signal structure_undo_requested()
signal structure_clear_requested()
signal ore_type_cycled()
signal road_finish_requested()
signal road_undo_requested()
signal road_clear_requested()
signal road_v3_toggled()
signal road_v3_cfg_changed(key: String, val: Variant)
signal road_preset_selected(preset_idx: int)
signal road_ramp_mode_cycled()
signal road_gates_toggled()
signal clear_terrain_requested()
signal biome_type_selected(biome_idx: int)
signal smooth_strength_changed(val: float)
signal tactile_delay_toggled()
signal road_edit_mode_toggled()
signal road_edit_snap_toggled()
signal road_edit_copy_requested()
signal road_edit_paste_requested()

const BiomeSplatMapScript = preload("res://map_editor/biome_splat_map.gd")

const TOOLS: Array[Dictionary] = [
	{ "name": "⛰️ Pincel Relieve", "desc": "Eleva o hunde la cota del terreno con suavizado", "color": Color(0.20, 0.65, 0.40) },
	{ "name": "🛣️ Road Tool",      "desc": "Clic en mapa para trazar carretera con inercia R>=25m", "color": Color(0.20, 0.55, 0.90) },
	{ "name": "💎 Vetas Minerales", "desc": "Clic en terreno para colocar yacimientos de mena", "color": Color(0.85, 0.60, 0.15) },
	{ "name": "🎲 Generar Mapa",    "desc": "Genera mundo procedural 5x5 chunks con FastNoiseLite", "color": Color(0.70, 0.35, 0.85) },
	{ "name": "🎨 Bioma / Suelo",   "desc": "Pinta Barro, Hierba, Tierra o Grava con fricción real", "color": Color(0.55, 0.42, 0.25) },
]

var _active_tool_idx: int = 1
var _tool_buttons: Array[Button] = []
var _struct_buttons: Array[Button] = []
var _terrain_row: HBoxContainer
var _struct_row: HBoxContainer
var _info_label: Label
var _preview_label: Label
var _context_hbox: HBoxContainer
var _bar_root: Control
var _bottom_panel: PanelContainer
var _preview_row: HBoxContainer
var _slider_wrapper: Control
var _slider_content: VBoxContainer
var _slider_tween: Tween
var _sculpt_top_panel: PanelContainer
var _btn_smooth: Button
var _btn_flatten: Button
var _sculpt_toggle_btn: Button
var _voxel_toggle_btn: Button
var _shortcuts_btn: Button
var _shortcuts_panel: PanelContainer
var _shortcuts_label: Label
var _shortcuts_open: bool = false
var _road_top_panel: PanelContainer
var _race_road_btn: Button
var _road_config_btn: Button
var _road_config_panel: PanelContainer
var _road_config_open: bool = false
var _road_spinboxes: Dictionary = {}
var _road_preset_buttons: Array[Button] = []
var _road_preset_idx: int = 1
var _road_ramp_btn: Button
var _road_ramp_idx: int = 0
var _road_gates_btn: Button
var _road_gates_enabled: bool = false
var _struct_catalog_btn: Button
var _struct_feedback_btn: Button
var _struct_snap_btn: Button
var _struct_catalog_panel: PanelContainer
var _struct_catalog_open: bool = false
var _biome_top_panel: PanelContainer
var _biome_buttons: Array[Button] = []
var _selected_biome_idx: int = 0
var _tactile_toggle_btn: Button
var _tactile_delay_enabled: bool = true
var _road_edit_mode_btn: Button
var _road_edit_panel: PanelContainer
var _road_edit_snap_btn: Button
var _road_box_rect: ColorRect
var _road_edit_active: bool = false
var _road_edit_snap: bool = false
var _gate_telemetry_panel: PanelContainer
var _gate_telemetry_label: Label

# Estado visual reflejado en la barra contextual
var _sculpt_lowering: bool = false
var _brush_radius: float = 8.0
var _ore_label: String = "Hierro"
var _voxel_enabled: bool = false
var _voxel_brush_mode: int = 0
var _structure_mode: bool = false
var _structure_preset_idx: int = 0
var _structure_yaw: float = 0.0
var _structure_demolish: bool = false
var _structure_snap: bool = true
var _road_v3_enabled: bool = true

const VOXEL_BRUSH_LABELS: Array[String] = ["⬆ Añadir", "⬇ Cavar", "〰️ Suavizar", "▬ Aplanar"]
const STRUCTURE_LABELS: Array[String] = ["🧱 Bloque", "📐 Rampa", "🏛️ Pilar", "🌉 Puente", "🚧 Muro", "⚡ Plataforma", "🚩 Spawn", "🚦 Partida", "🏁 Meta"]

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

	_bottom_panel = PanelContainer.new()
	_bottom_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom_panel.custom_minimum_size = Vector2(0, 52)
	_bottom_panel.offset_top = -52.0

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.06, 0.08, 0.12, 0.92)
	panel_sb.border_color = Color(0.20, 0.65, 0.45, 0.85)
	panel_sb.border_width_top = 2
	panel_sb.content_margin_left = 14.0
	panel_sb.content_margin_right = 14.0
	panel_sb.content_margin_top = 6.0
	panel_sb.content_margin_bottom = 6.0
	_bottom_panel.add_theme_stylebox_override("panel", panel_sb)
	_bar_root.add_child(_bottom_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	_bottom_panel.add_child(vbox)

	# Fila 0: Controles Rápidos de la herramienta activa (oculta si no hay botones)
	_preview_row = HBoxContainer.new()
	_preview_row.add_theme_constant_override("separation", 10)
	_preview_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(_preview_row)

	_preview_label = Label.new()
	_preview_label.visible = false
	_preview_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.78))
	_preview_row.add_child(_preview_label)

	_context_hbox = HBoxContainer.new()
	_context_hbox.add_theme_constant_override("separation", 6)
	_preview_row.add_child(_context_hbox)

	# Contenedor deslizante (misma animación subir/bajar que el editor de vehículos)
	_slider_wrapper = Control.new()
	_slider_wrapper.custom_minimum_size = Vector2(0, 32)
	_slider_wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_wrapper.clip_contents = true
	vbox.add_child(_slider_wrapper)

	_slider_content = VBoxContainer.new()
	_slider_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slider_content.add_theme_constant_override("separation", 4)
	_slider_wrapper.add_child(_slider_content)

	# Fila 1A: Botones principales de herramientas Terreno [1..4] + Alternar Estructuras + Guardar/Cargar
	_terrain_row = HBoxContainer.new()
	_terrain_row.custom_minimum_size = Vector2(0, 32)
	_terrain_row.add_theme_constant_override("separation", 8)
	_terrain_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_slider_content.add_child(_terrain_row)

	for i in range(TOOLS.size()):
		var t_info: Dictionary = TOOLS[i]
		var btn := Button.new()
		btn.text = "[%d] %s" % [i + 1, t_info["name"]]
		btn.tooltip_text = t_info["desc"]
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.custom_minimum_size = Vector2(142, 32)
		var tool_idx: int = i
		btn.pressed.connect(func(): select_tool(tool_idx))
		_terrain_row.add_child(btn)
		_tool_buttons.append(btn)

	var btn_to_struct := _make_aux_btn("🏗️ Estructuras [G]", func(): structure_mode_toggled.emit())
	btn_to_struct.custom_minimum_size = Vector2(148, 32)
	_terrain_row.add_child(btn_to_struct)

	# Fila 1B: HUD Alterna de Estructuras (todo en una misma fila)
	_struct_row = HBoxContainer.new()
	_struct_row.custom_minimum_size = Vector2(0, 32)
	_struct_row.add_theme_constant_override("separation", 10)
	_struct_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_slider_content.add_child(_struct_row)

	_struct_catalog_btn = _make_aux_btn("📚 Catálogo [Tab]", func(): toggle_structure_catalog())
	_struct_catalog_btn.name = "StructureCatalogBtn"
	_struct_catalog_btn.custom_minimum_size = Vector2(152, 32)
	_struct_row.add_child(_struct_catalog_btn)

	_struct_snap_btn = _make_aux_btn("🧲 Snap: ON", func(): structure_snap_toggled.emit())
	_struct_snap_btn.name = "StructureSnapBtn"
	_struct_snap_btn.custom_minimum_size = Vector2(128, 32)
	_struct_row.add_child(_struct_snap_btn)

	var btn_clear_struct := _make_aux_btn("🧹 Limpiar", func(): structure_clear_requested.emit())
	btn_clear_struct.custom_minimum_size = Vector2(116, 32)
	_struct_row.add_child(btn_clear_struct)

	var btn_to_terr := _make_aux_btn("🌍 Terreno [G]", func(): structure_mode_toggled.emit())
	btn_to_terr.custom_minimum_size = Vector2(138, 32)
	_struct_row.add_child(btn_to_terr)

	# Fila 2: Telemetría oculta para barra limpia (referencia mantenida para compatibilidad)
	_info_label = Label.new()
	_info_label.visible = false
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.add_theme_color_override("font_color", Color(0.75, 0.82, 0.88))
	vbox.add_child(_info_label)

	_build_sculpt_floating_hud(panel_sb)
	_build_road_floating_hud(panel_sb)
	_build_biome_floating_hud(panel_sb)
	_build_structure_catalog_hud(panel_sb)

	_tactile_toggle_btn = _make_aux_btn("⏳ Retardo: ON", func(): tactile_delay_toggled.emit())
	_tactile_toggle_btn.name = "TactileDelayToggleBtn"
	_tactile_toggle_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_tactile_toggle_btn.offset_left = -164.0
	_tactile_toggle_btn.offset_right = -14.0
	_tactile_toggle_btn.offset_bottom = -60.0
	_tactile_toggle_btn.offset_top = -96.0
	_tactile_toggle_btn.visible = false
	_bar_root.add_child(_tactile_toggle_btn)

func _build_road_floating_hud(base_sb: StyleBoxFlat) -> void:
	var box_sb := base_sb.duplicate() as StyleBoxFlat
	box_sb.border_width_top = 1
	box_sb.set_border_width_all(1)
	box_sb.set_corner_radius_all(6)
	box_sb.content_margin_left = 8.0; box_sb.content_margin_right = 8.0
	box_sb.content_margin_top = 8.0; box_sb.content_margin_bottom = 8.0

	# Panel superior izquierdo: Nueva Vía / Limpiar Vías (solo visible en Road Tool)
	_road_top_panel = PanelContainer.new()
	_road_top_panel.name = "RoadTopLeftPanel"
	_road_top_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_road_top_panel.offset_left = 14.0
	_road_top_panel.offset_top = 56.0
	_road_top_panel.add_theme_stylebox_override("panel", box_sb)
	_bar_root.add_child(_road_top_panel)

	var r_vbox := VBoxContainer.new()
	r_vbox.add_theme_constant_override("separation", 6)
	_road_top_panel.add_child(r_vbox)

	var btn_new := _make_aux_btn("➕ Nueva Vía", func(): road_finish_requested.emit())
	btn_new.custom_minimum_size = Vector2(130, 32)
	r_vbox.add_child(btn_new)

	var btn_clr := _make_aux_btn("🧹 Limpiar Vías", func(): road_clear_requested.emit())
	btn_clr.custom_minimum_size = Vector2(130, 32)
	r_vbox.add_child(btn_clr)

	var preset_names: Array[String] = ["🛣️ Autopista", "🛤️ Asfaltada", "🏜️ Pista Rally"]
	for pi in range(preset_names.size()):
		var p_idx: int = pi
		var pbtn := _make_aux_btn(preset_names[pi], func(): road_preset_selected.emit(p_idx))
		pbtn.custom_minimum_size = Vector2(130, 28)
		r_vbox.add_child(pbtn)
		_road_preset_buttons.append(pbtn)

	_road_ramp_btn = _make_aux_btn("📐 Subida: Directa", func(): road_ramp_mode_cycled.emit())
	_road_ramp_btn.custom_minimum_size = Vector2(142, 28)
	r_vbox.add_child(_road_ramp_btn)

	_road_gates_btn = _make_aux_btn("🏁 Líneas Meta: OFF", func(): road_gates_toggled.emit())
	_road_gates_btn.custom_minimum_size = Vector2(142, 28)
	r_vbox.add_child(_road_gates_btn)

	# Panel alternativo superior izquierdo: Modo Editar Nodos (Road Tool 2.0)
	_road_edit_panel = PanelContainer.new()
	_road_edit_panel.name = "RoadEditLeftPanel"
	_road_edit_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_road_edit_panel.offset_left = 14.0
	_road_edit_panel.offset_top = 56.0
	_road_edit_panel.add_theme_stylebox_override("panel", box_sb)
	_road_edit_panel.visible = false
	_bar_root.add_child(_road_edit_panel)

	var e_vbox := VBoxContainer.new()
	e_vbox.add_theme_constant_override("separation", 5)
	_road_edit_panel.add_child(e_vbox)

	_road_edit_snap_btn = _make_aux_btn("🧲 Rejilla: OFF", func(): road_edit_snap_toggled.emit())
	_road_edit_snap_btn.custom_minimum_size = Vector2(154, 28)
	e_vbox.add_child(_road_edit_snap_btn)

	var btn_copy := _make_aux_btn("📋 Copiar [Ctrl+C]", func(): road_edit_copy_requested.emit())
	btn_copy.custom_minimum_size = Vector2(154, 28)
	e_vbox.add_child(btn_copy)

	var btn_paste := _make_aux_btn("📌 Pegar [Ctrl+V]", func(): road_edit_paste_requested.emit())
	btn_paste.custom_minimum_size = Vector2(154, 28)
	e_vbox.add_child(btn_paste)

	# Botón alternador Modo Trazar / Modo Editar sobre race road
	_road_edit_mode_btn = _make_aux_btn("🛣️ Modo: Trazar", func(): road_edit_mode_toggled.emit())
	_road_edit_mode_btn.name = "RoadEditModeToggleBtn"
	_road_edit_mode_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_road_edit_mode_btn.offset_left = 14.0
	_road_edit_mode_btn.offset_right = 166.0
	_road_edit_mode_btn.offset_bottom = -102.0
	_road_edit_mode_btn.offset_top = -138.0
	_bar_root.add_child(_road_edit_mode_btn)

	_road_box_rect = ColorRect.new()
	_road_box_rect.name = "RoadBoxSelectRect"
	_road_box_rect.color = Color(0.25, 0.85, 1.0, 0.18)
	_road_box_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_road_box_rect.visible = false
	_bar_root.add_child(_road_box_rect)

	# Botón inferior izquierdo: race road: on/off
	_race_road_btn = _make_aux_btn("🏎️ race road: on", func(): road_v3_toggled.emit())
	_race_road_btn.name = "RoadRaceToggleBtn"
	_race_road_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_race_road_btn.offset_left = 14.0
	_race_road_btn.offset_right = 166.0
	_race_road_btn.offset_bottom = -60.0
	_race_road_btn.offset_top = -96.0
	_bar_root.add_child(_race_road_btn)

	# Botón inferior derecho: Config
	_road_config_btn = _make_aux_btn("⚙️ config", func():
		_road_config_open = not _road_config_open
		_sync_sculpt_floating_hud()
	)
	_road_config_btn.name = "RoadConfigBtn"
	_road_config_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_road_config_btn.offset_left = -126.0
	_road_config_btn.offset_right = -14.0
	_road_config_btn.offset_bottom = -60.0
	_road_config_btn.offset_top = -96.0
	_bar_root.add_child(_road_config_btn)

	# Panel de ajustes v3_cfg encima del botón config
	_road_config_panel = PanelContainer.new()
	_road_config_panel.name = "RoadConfigPanel"
	_road_config_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_road_config_panel.offset_left = -336.0
	_road_config_panel.offset_right = -14.0
	_road_config_panel.offset_bottom = -102.0
	_road_config_panel.offset_top = -340.0
	_road_config_panel.add_theme_stylebox_override("panel", box_sb)
	_road_config_panel.visible = false
	_bar_root.add_child(_road_config_panel)

	# Ventana flotante de telemetría al seleccionar una línea de Partida / Meta
	_gate_telemetry_panel = PanelContainer.new()
	_gate_telemetry_panel.name = "GateTelemetryPanel"
	_gate_telemetry_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_gate_telemetry_panel.offset_left = -336.0
	_gate_telemetry_panel.offset_right = -14.0
	_gate_telemetry_panel.offset_top = 56.0
	_gate_telemetry_panel.offset_bottom = 228.0
	_gate_telemetry_panel.add_theme_stylebox_override("panel", box_sb)
	_gate_telemetry_panel.visible = false
	_bar_root.add_child(_gate_telemetry_panel)

	var gt_vbox := VBoxContainer.new()
	gt_vbox.add_theme_constant_override("separation", 5)
	_gate_telemetry_panel.add_child(gt_vbox)

	var gt_hdr := HBoxContainer.new()
	gt_vbox.add_child(gt_hdr)
	var gt_title := Label.new()
	gt_title.text = "📊 Telemetría de Tramo"
	gt_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gt_title.add_theme_color_override("font_color", Color(0.45, 0.95, 0.78))
	gt_hdr.add_child(gt_title)
	var gt_close := _make_aux_btn("✕", func(): hide_gate_telemetry())
	gt_close.custom_minimum_size = Vector2(26, 24)
	gt_hdr.add_child(gt_close)

	_gate_telemetry_label = Label.new()
	_gate_telemetry_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gate_telemetry_label.add_theme_font_size_override("font_size", 11)
	_gate_telemetry_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.96))
	gt_vbox.add_child(_gate_telemetry_label)

	var cfg_vbox := VBoxContainer.new()
	cfg_vbox.add_theme_constant_override("separation", 6)
	_road_config_panel.add_child(cfg_vbox)

	var cfg_title := Label.new()
	cfg_title.text = "⚙️ Ajustes de Carretera (V3)"
	cfg_title.add_theme_color_override("font_color", Color(0.45, 0.95, 0.78))
	cfg_vbox.add_child(cfg_title)

	var specs: Array[Dictionary] = [
		{ "key": "tier_max_bank_deg",  "label": "Peralte máx. amplio (°)",    "min": 0.0,  "max": 65.0,  "step": 1.0, "val": 32.0,  "is_int": false },
		{ "key": "tier_cap_small_deg", "label": "Peralte máx. cerrado (°)",   "min": 0.0,  "max": 45.0,  "step": 1.0, "val": 8.0,   "is_int": false },
		{ "key": "cap_radius_lo",      "label": "Radio curva cerrada (m)",    "min": 5.0,  "max": 200.0, "step": 5.0, "val": 30.0,  "is_int": false },
		{ "key": "cap_radius_hi",      "label": "Radio curva amplia (m)",     "min": 10.0, "max": 400.0, "step": 5.0, "val": 120.0, "is_int": false },
		{ "key": "banked_radius_m",    "label": "Radio máx. con peralte (m)", "min": 10.0, "max": 500.0, "step": 10.0,"val": 160.0, "is_int": false },
		{ "key": "tier_substeps",      "label": "Suavizado escalones",        "min": 1.0,  "max": 10.0,  "step": 1.0, "val": 3.0,   "is_int": true  },
		{ "key": "shoulder_width",     "label": "Extensión cuneta (m)",       "min": 0.0,  "max": 5.0,   "step": 0.25,"val": 1.0,   "is_int": false },
	]
	for sp: Dictionary in specs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl := Label.new()
		lbl.text = sp["label"]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var sb := SpinBox.new()
		sb.min_value = sp["min"]
		sb.max_value = sp["max"]
		sb.step = sp["step"]
		sb.value = sp["val"]
		sb.custom_minimum_size = Vector2(92, 26)
		var k: String = sp["key"]
		var as_int: bool = sp["is_int"]
		sb.value_changed.connect(func(v: float):
			road_v3_cfg_changed.emit(k, int(roundi(v)) if as_int else v)
		)
		row.add_child(sb)
		cfg_vbox.add_child(row)
		_road_spinboxes[k] = sb

func _build_sculpt_floating_hud(base_sb: StyleBoxFlat) -> void:
	# Panel superior izquierdo: Suavizar / Aplanar (solo visible con Pincel Relieve activo)
	_sculpt_top_panel = PanelContainer.new()
	_sculpt_top_panel.name = "SculptTopLeftPanel"
	_sculpt_top_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_sculpt_top_panel.offset_left = 14.0
	_sculpt_top_panel.offset_top = 56.0
	var top_sb := base_sb.duplicate() as StyleBoxFlat
	top_sb.border_width_top = 1
	top_sb.set_border_width_all(1)
	top_sb.set_corner_radius_all(6)
	top_sb.content_margin_left = 8.0; top_sb.content_margin_right = 8.0
	top_sb.content_margin_top = 8.0; top_sb.content_margin_bottom = 8.0
	_sculpt_top_panel.add_theme_stylebox_override("panel", top_sb)
	_bar_root.add_child(_sculpt_top_panel)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 6)
	_sculpt_top_panel.add_child(top_vbox)

	_btn_smooth = _make_aux_btn("〰️ Suavizar", func(): voxel_brush_selected.emit(2))
	_btn_smooth.custom_minimum_size = Vector2(118, 32)
	top_vbox.add_child(_btn_smooth)

	_btn_flatten = _make_aux_btn("▬ Aplanar", func(): voxel_brush_selected.emit(3))
	_btn_flatten.custom_minimum_size = Vector2(118, 32)
	top_vbox.add_child(_btn_flatten)

	var sm_lbl := Label.new()
	sm_lbl.text = "Suavidad: 35%"
	sm_lbl.add_theme_font_size_override("font_size", 11)
	sm_lbl.add_theme_color_override("font_color", Color(0.75, 0.90, 0.85))
	top_vbox.add_child(sm_lbl)

	var sm_slider := HSlider.new()
	sm_slider.min_value = 0.10
	sm_slider.max_value = 1.00
	sm_slider.step = 0.05
	sm_slider.value = 0.35
	sm_slider.custom_minimum_size = Vector2(118, 18)
	sm_slider.focus_mode = Control.FOCUS_NONE
	sm_slider.value_changed.connect(func(v: float):
		sm_lbl.text = "Suavidad: %d%%" % int(roundi(v * 100.0))
		smooth_strength_changed.emit(v)
	)
	top_vbox.add_child(sm_slider)

	# Botón inferior izquierdo sobre Añadir/Cavar: Voxel ON/OFF
	_voxel_toggle_btn = _make_aux_btn("🧱 Voxel: ON", func(): voxel_mode_toggled.emit())
	_voxel_toggle_btn.name = "SculptVoxelToggle"
	_voxel_toggle_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_voxel_toggle_btn.offset_left = 14.0
	_voxel_toggle_btn.offset_right = 142.0
	_voxel_toggle_btn.offset_bottom = -102.0
	_voxel_toggle_btn.offset_top = -138.0
	_bar_root.add_child(_voxel_toggle_btn)

	# Botón inferior izquierdo sobre la barra: Añadir <-> Cavar (alterna al presionar)
	_sculpt_toggle_btn = _make_aux_btn("⬆ Añadir", func(): _on_sculpt_toggle_pressed())
	_sculpt_toggle_btn.name = "SculptAddDigToggle"
	_sculpt_toggle_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_sculpt_toggle_btn.offset_left = 14.0
	_sculpt_toggle_btn.offset_right = 142.0
	_sculpt_toggle_btn.offset_bottom = -60.0
	_sculpt_toggle_btn.offset_top = -96.0
	_bar_root.add_child(_sculpt_toggle_btn)

	# Esquina superior derecha: Botón colapsable [F1] Atajos
	_shortcuts_btn = _make_aux_btn("⌨️ [F1] Atajos", func(): toggle_shortcuts_panel())
	_shortcuts_btn.name = "TerrainShortcutsBtn"
	_shortcuts_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_shortcuts_btn.offset_left = -142.0
	_shortcuts_btn.offset_right = -14.0
	_shortcuts_btn.offset_top = 12.0
	_shortcuts_btn.offset_bottom = 44.0
	_bar_root.add_child(_shortcuts_btn)

	_shortcuts_panel = PanelContainer.new()
	_shortcuts_panel.name = "TerrainShortcutsPanel"
	_shortcuts_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_shortcuts_panel.offset_left = -260.0
	_shortcuts_panel.offset_right = -14.0
	_shortcuts_panel.offset_top = 50.0
	_shortcuts_panel.add_theme_stylebox_override("panel", top_sb)
	_shortcuts_panel.visible = false
	_bar_root.add_child(_shortcuts_panel)

	_shortcuts_label = Label.new()
	_shortcuts_label.add_theme_color_override("font_color", Color(0.85, 0.94, 0.92))
	_shortcuts_label.text = ""
	_shortcuts_panel.add_child(_shortcuts_label)

func _build_biome_floating_hud(base_sb: StyleBoxFlat) -> void:
	var box_sb := base_sb.duplicate() as StyleBoxFlat
	box_sb.border_width_top = 1
	box_sb.set_border_width_all(1)
	box_sb.set_corner_radius_all(6)
	box_sb.content_margin_left = 8.0; box_sb.content_margin_right = 8.0
	box_sb.content_margin_top = 8.0; box_sb.content_margin_bottom = 8.0

	_biome_top_panel = PanelContainer.new()
	_biome_top_panel.name = "BiomeTopLeftPanel"
	_biome_top_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_biome_top_panel.offset_left = 14.0
	_biome_top_panel.offset_top = 56.0
	_biome_top_panel.add_theme_stylebox_override("panel", box_sb)
	_biome_top_panel.visible = false
	_bar_root.add_child(_biome_top_panel)

	var b_vbox := VBoxContainer.new()
	b_vbox.add_theme_constant_override("separation", 6)
	_biome_top_panel.add_child(b_vbox)

	for i in range(BiomeSplatMapScript.BIOME_LABELS.size()):
		var b_idx: int = i
		var btn := _make_aux_btn(BiomeSplatMapScript.BIOME_LABELS[i], func(): biome_type_selected.emit(b_idx))
		btn.custom_minimum_size = Vector2(154, 30)
		b_vbox.add_child(btn)
		_biome_buttons.append(btn)

func _build_structure_catalog_hud(base_sb: StyleBoxFlat) -> void:
	var box_sb := base_sb.duplicate() as StyleBoxFlat
	box_sb.border_width_top = 1
	box_sb.set_border_width_all(1)
	box_sb.set_corner_radius_all(8)
	box_sb.content_margin_left = 12.0; box_sb.content_margin_right = 12.0
	box_sb.content_margin_top = 10.0; box_sb.content_margin_bottom = 10.0

	_struct_feedback_btn = _make_aux_btn(STRUCTURE_LABELS[0], func(): toggle_structure_catalog())
	_struct_feedback_btn.name = "StructureFeedbackBtn"
	_struct_feedback_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_struct_feedback_btn.offset_left = -84.0
	_struct_feedback_btn.offset_right = 84.0
	_struct_feedback_btn.offset_bottom = -58.0
	_struct_feedback_btn.offset_top = -90.0
	_struct_feedback_btn.modulate = Color(0.55, 1.0, 0.78)
	_struct_feedback_btn.visible = false
	_bar_root.add_child(_struct_feedback_btn)

	_struct_catalog_panel = PanelContainer.new()
	_struct_catalog_panel.name = "StructureCatalogPanel"
	_struct_catalog_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_struct_catalog_panel.offset_left = -280.0
	_struct_catalog_panel.offset_right = 280.0
	_struct_catalog_panel.offset_bottom = -96.0
	_struct_catalog_panel.offset_top = -224.0
	_struct_catalog_panel.add_theme_stylebox_override("panel", box_sb)
	_struct_catalog_panel.visible = false
	_bar_root.add_child(_struct_catalog_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_struct_catalog_panel.add_child(vbox)

	var title := Label.new()
	title.text = "📚 Catálogo de Estructuras ([1..7] | [Tab] cerrar)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.45, 0.95, 0.78))
	vbox.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)

	for i in range(STRUCTURE_LABELS.size()):
		var p_idx: int = i
		var sbtn := _make_aux_btn("[%d] %s" % [i + 1, STRUCTURE_LABELS[i]], func():
			structure_preset_selected.emit(p_idx)
			set_structure_catalog_open(false)
		)
		sbtn.custom_minimum_size = Vector2(126, 34)
		grid.add_child(sbtn)
		_struct_buttons.append(sbtn)

func toggle_structure_catalog() -> void:
	set_structure_catalog_open(not _struct_catalog_open)

func set_structure_catalog_open(open: bool) -> void:
	_struct_catalog_open = open and _structure_mode
	if _struct_catalog_panel:
		_struct_catalog_panel.visible = _struct_catalog_open
	if _struct_catalog_btn:
		_struct_catalog_btn.modulate = Color(0.55, 1.0, 0.78) if _struct_catalog_open else Color.WHITE

func toggle_shortcuts_panel() -> void:
	_shortcuts_open = not _shortcuts_open
	if _shortcuts_panel:
		_shortcuts_panel.visible = _shortcuts_open
	_update_shortcuts_text()

func _update_shortcuts_text() -> void:
	if _shortcuts_label == null:
		return
	if _structure_mode:
		_shortcuts_label.text = "Clic Izq: Colocar / Demoler\n[Tab]: Catálogo de Estructuras\n[R]: Rotar 45° | [X]: Colocar/Demoler\nCtrl+Z / Ctrl+Y: Deshacer / Rehacer\nCtrl+S / Ctrl+L: Guardar / Cargar\n[G]: Volver a Terreno"
		return
	match _active_tool_idx:
		0:
			_shortcuts_label.text = "Clic Izq: Esculpir\nShift + Clic: Invertir\n[Tab]: Rotar pincel\nMantener [R] + Mouse: Radio +/-\nCtrl+Z / Ctrl+Y: Deshacer / Rehacer\nCtrl+S / Ctrl+L: Guardar / Cargar\nDer / Rueda: Cámara"
		1:
			if _road_edit_active:
				_shortcuts_label.text = "Clic / Recuadro: Seleccionar Nodos\nShift+Clic: Añadir | Ctrl+A: Todos\nArrastrar: Mover grupo\n[E / Q]: Subir / Bajar seleccionados\nCtrl+C / Ctrl+V: Copiar / Pegar\n[S]: Rejilla 2m | [Supr/X]: Borrar"
			else:
				_shortcuts_label.text = "Clic Izq: Nuevo RoadNode\nArrastrar Nodo: Mover en vivo\nShift+Rueda / [E][Q]: Altura Puente\n[X / Supr] en Nodo: Borrar Nodo\nShift+[X / Supr]: Borrar Vía\nCtrl+Z / Ctrl+Y: Deshacer / Rehacer\nEnter: Nueva vía | [Tab]: Preajuste"
		2:
			_shortcuts_label.text = "Clic Izq: Colocar veta\n[Tab]: Cambiar mena\nCtrl+Z / Ctrl+Y: Deshacer / Rehacer\nCtrl+S / Ctrl+L: Guardar / Cargar\nDer / Rueda: Cámara"
		3:
			_shortcuts_label.text = "Clic en Regenerar: Nuevo mundo\n[G]: Modo Estructuras\nCtrl+S / Ctrl+L: Guardar / Cargar"
		4:
			_shortcuts_label.text = "Clic Izq / Arrastrar: Pintar Bioma\n[Tab]: Cambiar superficie\nMantener [R] + Mouse: Radio +/-\nCtrl+Z / Ctrl+Y: Deshacer / Rehacer\nCtrl+S / Ctrl+L: Guardar / Cargar\nDer / Rueda: Cámara"

func _on_sculpt_toggle_pressed() -> void:
	if _voxel_enabled:
		var next_mode := 1 if _voxel_brush_mode == 0 else 0
		voxel_brush_selected.emit(next_mode)
	else:
		sculpt_mode_toggled.emit()

func _sync_sculpt_floating_hud() -> void:
	var show_sculpt: bool = (_active_tool_idx == 0 and not _structure_mode)
	if _sculpt_top_panel:
		_sculpt_top_panel.visible = show_sculpt and _voxel_enabled
		if _btn_smooth:
			_btn_smooth.modulate = Color(0.55, 1.0, 0.78) if _voxel_brush_mode == 2 else Color.WHITE
		if _btn_flatten:
			_btn_flatten.modulate = Color(0.55, 1.0, 0.78) if _voxel_brush_mode == 3 else Color.WHITE
	if _sculpt_toggle_btn:
		_sculpt_toggle_btn.visible = show_sculpt
		if _voxel_enabled:
			var is_dig := (_voxel_brush_mode == 1)
			_sculpt_toggle_btn.text = "⬇ Cavar" if is_dig else "⬆ Añadir"
			if _voxel_brush_mode == 0:
				_sculpt_toggle_btn.modulate = Color(0.55, 1.0, 0.78)
			elif _voxel_brush_mode == 1:
				_sculpt_toggle_btn.modulate = Color(1.0, 0.72, 0.45)
			else:
				_sculpt_toggle_btn.modulate = Color(0.85, 0.90, 0.95)
		else:
			_sculpt_toggle_btn.text = "⬇ Hundir" if _sculpt_lowering else "⬆ Elevar"
			_sculpt_toggle_btn.modulate = Color(1.0, 0.72, 0.45) if _sculpt_lowering else Color(0.55, 1.0, 0.78)
	if _voxel_toggle_btn:
		_voxel_toggle_btn.visible = show_sculpt
		_voxel_toggle_btn.text = "🧱 Voxel: ON" if _voxel_enabled else "🧱 Voxel: OFF"
		_voxel_toggle_btn.modulate = Color(0.55, 1.0, 0.78) if _voxel_enabled else Color(0.85, 0.85, 0.85)
	var show_road: bool = (_active_tool_idx == 1 and not _structure_mode)
	if _road_top_panel:
		_road_top_panel.visible = show_road and not _road_edit_active
		for i in range(_road_preset_buttons.size()):
			_road_preset_buttons[i].modulate = Color(0.55, 1.0, 0.78) if i == _road_preset_idx else Color.WHITE
	if _road_edit_panel:
		_road_edit_panel.visible = show_road and _road_edit_active
	if _road_edit_snap_btn:
		_road_edit_snap_btn.text = "🧲 Rejilla: 2m" if _road_edit_snap else "🧲 Rejilla: OFF"
		_road_edit_snap_btn.modulate = Color(0.55, 1.0, 0.78) if _road_edit_snap else Color.WHITE
	if _road_edit_mode_btn:
		_road_edit_mode_btn.visible = show_road
		_road_edit_mode_btn.text = "✏️ Modo: Editar" if _road_edit_active else "🛣️ Modo: Trazar"
		_road_edit_mode_btn.modulate = Color(1.0, 0.85, 0.35) if _road_edit_active else Color(0.55, 1.0, 0.78)
	if _race_road_btn:
		_race_road_btn.visible = show_road
		_race_road_btn.text = "🏎️ race road: on" if _road_v3_enabled else "🏎️ race road: off"
		_race_road_btn.modulate = Color(0.55, 1.0, 0.78) if _road_v3_enabled else Color(0.85, 0.85, 0.85)
	if _road_config_btn: _road_config_btn.visible = show_road
	if _road_config_panel: _road_config_panel.visible = show_road and _road_config_open
	if not show_road and _gate_telemetry_panel: _gate_telemetry_panel.visible = false
	var show_biome: bool = (_active_tool_idx == 4 and not _structure_mode)
	if _biome_top_panel:
		_biome_top_panel.visible = show_biome
		for i in range(_biome_buttons.size()):
			_biome_buttons[i].modulate = Color(0.55, 1.0, 0.78) if i == _selected_biome_idx else Color.WHITE
	if _tactile_toggle_btn:
		_tactile_toggle_btn.visible = (show_sculpt or show_biome)
		_tactile_toggle_btn.text = "⏳ Retardo: ON" if _tactile_delay_enabled else "⏳ Retardo: OFF"
		_tactile_toggle_btn.modulate = Color(0.55, 1.0, 0.78) if _tactile_delay_enabled else Color(0.85, 0.85, 0.85)
	_update_shortcuts_text()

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

func update_preview_state(sculpt_lowering: bool, radius: float, ore_name: String) -> void:
	_sculpt_lowering = sculpt_lowering
	_brush_radius = radius
	_ore_label = ore_name
	_rebuild_context_bar()

func set_voxel_brush_state(voxel_enabled: bool, brush_mode: int) -> void:
	_voxel_enabled = voxel_enabled
	_voxel_brush_mode = clampi(brush_mode, 0, VOXEL_BRUSH_LABELS.size() - 1)
	_rebuild_context_bar()

func set_road_v3_state(enabled: bool) -> void:
	_road_v3_enabled = enabled
	_rebuild_context_bar()

func set_road_preset_state(preset_idx: int) -> void:
	_road_preset_idx = clampi(preset_idx, 0, 2)
	_rebuild_context_bar()

func set_road_cfg_value(key: String, val: float) -> void:
	if _road_spinboxes.has(key):
		var sb: SpinBox = _road_spinboxes[key]
		if sb:
			sb.set_value_no_signal(val)

func set_road_ramp_mode_state(mode_idx: int) -> void:
	_road_ramp_idx = clampi(mode_idx, 0, 2)
	const LABELS: Array[String] = ["📐 Subida: Directa", "⛰️ Subida: Terraplén", "🐍 Subida: Serpentina"]
	if _road_ramp_btn:
		_road_ramp_btn.text = LABELS[_road_ramp_idx]

func show_gate_telemetry(gate_info: Dictionary, records: Array) -> void:
	if _gate_telemetry_panel == null or _gate_telemetry_label == null:
		return
	var gtype := str(gate_info.get("gate_type", ""))
	var type_txt := "🚦 Partida" if gtype == "start" else ("🏁 Partida / Meta" if gtype == "start_finish" else "🏁 Meta")
	var tid := str(gate_info.get("track_id", ""))
	var is_road := bool(gate_info.get("from_road", false))
	var lines: Array[String] = [
		"%s  |  Origen: %s" % [type_txt, ("Carretera" if is_road else "Libre")],
		"Vínculo: %s" % (tid if tid != "" else "Sin vincular"),
		"──────────────────────────",
	]
	if records.is_empty():
		lines.append("Sin tiempos registrados aún.\nCruza esta línea en modo Conducir.")
	else:
		var medals: Array[String] = ["🥇", "🥈", "🥉"]
		for i in range(mini(records.size(), 3)):
			var r: Dictionary = records[i]
			var t_s := float(r.get("time_s", 0.0))
			var mins := int(t_s / 60.0)
			var rem := fmod(t_s, 60.0)
			var t_str := "%02d:%06.3f" % [mins, rem]
			lines.append("%s %s | Máx %.0f km/h | Prom %.0f km/h | %.0f m" % [
				medals[i], t_str,
				float(r.get("max_speed_kmh", 0.0)),
				float(r.get("avg_speed_kmh", 0.0)),
				float(r.get("distance_m", 0.0)),
			])
	_gate_telemetry_label.text = "\n".join(lines)
	_gate_telemetry_panel.visible = true

func hide_gate_telemetry() -> void:
	if _gate_telemetry_panel:
		_gate_telemetry_panel.visible = false

func set_road_gates_state(enabled: bool) -> void:
	_road_gates_enabled = enabled
	if _road_gates_btn:
		_road_gates_btn.text = "🏁 Líneas Meta: ON" if enabled else "🏁 Líneas Meta: OFF"
		_road_gates_btn.modulate = Color(0.55, 1.0, 0.78) if enabled else Color.WHITE

func set_biome_state(biome_idx: int) -> void:
	_selected_biome_idx = clampi(biome_idx, 0, BiomeSplatMapScript.BIOME_LABELS.size() - 1)
	_rebuild_context_bar()

func set_tactile_delay_state(enabled: bool) -> void:
	_tactile_delay_enabled = enabled
	_sync_sculpt_floating_hud()

func set_road_edit_state(edit_active: bool, snap_on: bool) -> void:
	_road_edit_active = edit_active
	_road_edit_snap = snap_on
	_sync_sculpt_floating_hud()

func set_road_box_select(active: bool, rect: Rect2 = Rect2()) -> void:
	if _road_box_rect == null:
		return
	_road_box_rect.visible = active
	if active:
		_road_box_rect.position = rect.position
		_road_box_rect.size = rect.size

func set_structure_hud_state(active: bool, preset_idx: int, yaw_deg: float, demolish: bool, snap: bool) -> void:
	_structure_mode = active
	_structure_preset_idx = clampi(preset_idx, 0, STRUCTURE_LABELS.size() - 1)
	_structure_yaw = yaw_deg
	_structure_demolish = demolish
	_structure_snap = snap
	_animate_slider_mode(active)
	if not active:
		set_structure_catalog_open(false)
	if _struct_feedback_btn:
		_struct_feedback_btn.visible = active
		_struct_feedback_btn.text = ("🗑️ " if demolish else "") + STRUCTURE_LABELS[_structure_preset_idx]
		_struct_feedback_btn.modulate = Color(1.0, 0.55, 0.50) if demolish else Color(0.55, 1.0, 0.78)
	if _struct_snap_btn:
		_struct_snap_btn.text = "🧲 Snap: ON" if _structure_snap else "🧲 Snap: OFF"
	for i in range(_struct_buttons.size()):
		_struct_buttons[i].modulate = Color(0.55, 1.0, 0.78) if i == _structure_preset_idx else Color.WHITE
	_rebuild_context_bar()

func _animate_slider_mode(structure_active: bool) -> void:
	if _slider_content == null:
		return
	var target_y: float = -36.0 if structure_active else 0.0
	if is_instance_valid(_slider_tween) and _slider_tween.is_running():
		_slider_tween.kill()
	if is_inside_tree():
		_slider_tween = create_tween()
		_slider_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_slider_tween.tween_property(_slider_content, "position:y", target_y, 0.22)
	else:
		_slider_content.position.y = target_y

func _rebuild_context_bar() -> void:
	if _context_hbox == null or _preview_label == null:
		return
	_sync_sculpt_floating_hud()
	for ch in _context_hbox.get_children():
		_context_hbox.remove_child(ch)
		ch.queue_free()

	if _structure_mode:
		var s_name := STRUCTURE_LABELS[_structure_preset_idx]
		var act_str := "🗑️ Demoler" if _structure_demolish else "🔨 Colocar"
		_preview_label.text = "🏗️ Estructuras [%s | Rot: %.0f° | %s]" % [s_name, _structure_yaw, act_str]
	else:
		match _active_tool_idx:
			0:
				if _voxel_enabled:
					var b_name := VOXEL_BRUSH_LABELS[_voxel_brush_mode]
					_preview_label.text = "⛰️ %s | Radio: %.0fm" % [b_name, _brush_radius]
				else:
					var mode_str := "⬇ Hundir" if _sculpt_lowering else "⬆ Elevar"
					_preview_label.text = "⛰️ %s | Radio: %.0fm" % [mode_str, _brush_radius]
			1:
				_preview_label.text = "👁️ Vista Previa: Trazado V3 Acordeón (Catmull-Rom + PCHIP + Peralte) — Clic Izq: Nodo | Backspace: Deshacer" if _road_v3_enabled else "👁️ Vista Previa: Trazado curvo dinámico — Clic Izq: Poner Nodo | Backspace: Deshacer"
			2:
				_preview_label.text = "👁️ Vista Previa: Fantasma de cristal 3D [%s] (Verde=Válido | Rojo=En vía) — Clic Izq: Colocar Veta" % _ore_label
				_context_hbox.add_child(_make_aux_btn("💎 Mena: %s" % _ore_label, func(): ore_type_cycled.emit()))
			3:
				_preview_label.text = "👁️ Vista Previa: Relieve 5x5 chunks (320x320m) con FastNoiseLite, terraplén vial y vetas minerales"
				_context_hbox.add_child(_make_aux_btn("🎲 Regenerar", func(): generate_requested.emit()))
				var map_mode_btn := _make_aux_btn("🧱 Mapa: Voxel" if _voxel_enabled else "🗺️ Mapa: Default", func(): voxel_mode_toggled.emit())
				map_mode_btn.custom_minimum_size = Vector2(128, 30)
				_context_hbox.add_child(map_mode_btn)
				_context_hbox.add_child(_make_aux_btn("🧹 Limpiar Todo", func(): clear_terrain_requested.emit()))

	var has_ctx: bool = _context_hbox.get_child_count() > 0
	if _preview_row:
		_preview_row.visible = has_ctx
	if _bottom_panel:
		var h: float = 88.0 if has_ctx else 52.0
		_bottom_panel.custom_minimum_size = Vector2(0, h)
		_bottom_panel.offset_top = -h

func set_info_text(txt: String) -> void:
	if _info_label:
		_info_label.text = txt
