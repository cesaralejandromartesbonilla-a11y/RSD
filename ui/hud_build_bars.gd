## hud_build_bars.gd
## Constructores reutilizables de estilos, paneles y sub-barras de HudBuild.

class_name HudBuildBars
extends RefCounted

static func make_panel_style(bg: Color, border: Color, radius: int = 6, margin_x: float = 8.0, margin_y: float = 4.0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(1)
	st.set_corner_radius_all(radius)
	st.content_margin_left = margin_x
	st.content_margin_right = margin_x
	st.content_margin_top = margin_y
	st.content_margin_bottom = margin_y
	return st

static func make_styled_button(text: String, min_size: Vector2, bg: Color, border: Color, font_size: int = 11, radius: int = 4) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.add_theme_font_size_override("font_size", font_size)
	btn.focus_mode = Control.FOCUS_NONE
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(1)
	st.set_corner_radius_all(radius)
	btn.add_theme_stylebox_override("normal", st)
	return btn

static func create_subbar_panel(parent: Control, panel_name: String, border_color: Color) -> Dictionary:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.visible = false
	panel.add_theme_stylebox_override("panel", make_panel_style(Color(0.08, 0.10, 0.14, 0.92), border_color))
	parent.add_child(panel)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	panel.add_child(hbox)
	return { "panel": panel, "hbox": hbox }
