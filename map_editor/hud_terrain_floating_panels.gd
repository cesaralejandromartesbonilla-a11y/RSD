## hud_terrain_floating_panels.gd
## Constructores de paneles flotantes reutilizables para HudTerrainBuild
## (biomas, catálogo de estructuras y estilos base).

class_name HudTerrainFloatingPanels
extends RefCounted

const BiomeSplatMapScript = preload("res://map_editor/biome_splat_map.gd")

static func make_floating_box_style(base_sb: StyleBoxFlat, radius: int = 6, pad_x: float = 8.0, pad_y: float = 8.0) -> StyleBoxFlat:
	var box_sb := base_sb.duplicate() as StyleBoxFlat
	box_sb.set_border_width_all(1)
	box_sb.set_corner_radius_all(radius)
	box_sb.content_margin_left = pad_x
	box_sb.content_margin_right = pad_x
	box_sb.content_margin_top = pad_y
	box_sb.content_margin_bottom = pad_y
	return box_sb

static func build_biome_panel(bar_root: Control, base_sb: StyleBoxFlat, make_btn_fn: Callable, on_biome_cb: Callable) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = "BiomeTopLeftPanel"
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 14.0
	panel.offset_top = 56.0
	panel.add_theme_stylebox_override("panel", make_floating_box_style(base_sb, 6, 8.0, 8.0))
	panel.visible = false
	bar_root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var buttons: Array[Button] = []
	for i in range(BiomeSplatMapScript.BIOME_LABELS.size()):
		var b_idx: int = i
		var btn: Button = make_btn_fn.call(BiomeSplatMapScript.BIOME_LABELS[i], func(): on_biome_cb.call(b_idx))
		btn.custom_minimum_size = Vector2(154, 30)
		vbox.add_child(btn)
		buttons.append(btn)
	return { "panel": panel, "buttons": buttons }

static func build_structure_catalog_panel(
	bar_root: Control,
	base_sb: StyleBoxFlat,
	labels: Array,
	make_btn_fn: Callable,
	on_toggle_cb: Callable,
	on_select_cb: Callable
) -> Dictionary:
	var feedback_btn: Button = make_btn_fn.call(str(labels[0]), on_toggle_cb)
	feedback_btn.name = "StructureFeedbackBtn"
	feedback_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	feedback_btn.offset_left = -84.0
	feedback_btn.offset_right = 84.0
	feedback_btn.offset_bottom = -58.0
	feedback_btn.offset_top = -90.0
	feedback_btn.modulate = Color(0.55, 1.0, 0.78)
	feedback_btn.visible = false
	bar_root.add_child(feedback_btn)

	var panel := PanelContainer.new()
	panel.name = "StructureCatalogPanel"
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -280.0
	panel.offset_right = 280.0
	panel.offset_bottom = -96.0
	panel.offset_top = -224.0
	panel.add_theme_stylebox_override("panel", make_floating_box_style(base_sb, 8, 12.0, 10.0))
	panel.visible = false
	bar_root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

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

	var buttons: Array[Button] = []
	for i in range(labels.size()):
		var p_idx: int = i
		var sbtn: Button = make_btn_fn.call("[%d] %s" % [i + 1, labels[i]], func(): on_select_cb.call(p_idx))
		sbtn.custom_minimum_size = Vector2(126, 34)
		grid.add_child(sbtn)
		buttons.append(sbtn)
	return { "feedback_btn": feedback_btn, "panel": panel, "buttons": buttons }
