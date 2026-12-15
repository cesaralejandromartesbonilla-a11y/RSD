## part_config_panel.gd
## Panel dinámico de configuración por bloque (⚙️ Configurar).
## Se rellena únicamente con los ajustes compatibles del bloque seleccionado.

class_name PartConfigPanel
extends CanvasLayer

const PartData = preload("res://core/part_data.gd")

signal closed()

var _panel: PanelContainer
var _title_lbl: Label
var _content_vbox: VBoxContainer
var _graph: Node = null
var _cfg: PartConfig = null
var _listening_key_field: String = ""
var _listening_btn: Button = null

func _ready() -> void:
	layer = 14
	_build_ui()
	visible = false

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(300, 140)
	_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_panel.offset_left = -330.0
	_panel.offset_right = -20.0
	_panel.offset_top = -120.0
	_panel.offset_bottom = 120.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.16, 0.94)
	sb.border_color = Color(0.65, 0.55, 0.25)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 8)
	_panel.add_child(main_v)

	var hdr := HBoxContainer.new()
	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 15)
	hdr.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.pressed.connect(close)
	hdr.add_child(close_btn)
	main_v.add_child(hdr)

	main_v.add_child(HSeparator.new())

	_content_vbox = VBoxContainer.new()
	_content_vbox.add_theme_constant_override("separation", 6)
	main_v.add_child(_content_vbox)

func open_for_part(graph: Node, cfg: PartConfig) -> void:
	_graph = graph
	_cfg = cfg
	_listening_key_field = ""
	_listening_btn = null
	_populate_fields()
	visible = true

func close() -> void:
	_listening_key_field = ""
	_listening_btn = null
	visible = false
	closed.emit()

func _populate_fields() -> void:
	for ch in _content_vbox.get_children():
		ch.queue_free()
	if _cfg == null:
		return
	_title_lbl.text = "⚙️ " + PartData.get_part_name(_cfg.part_type)

	if PartData.is_piston(_cfg.part_type):
		var settings: Dictionary = _graph.call("get_part_settings", _cfg.position) if (_graph != null and _graph.has_method("get_part_settings")) else {}
		var ext_key: String = str(settings.get("extend_key", "E"))
		var ret_key: String = str(settings.get("retract_key", "Q"))
		var specs: Dictionary = PartData.get_piston_specs(_cfg.part_type)
		var stroke_val: float = float(settings.get("stroke_m", specs["stroke"]))

		_add_key_row("Estirar:", "extend_key", ext_key)
		_add_key_row("Retraer:", "retract_key", ret_key)
		_add_spin_row("Carrera (m):", "stroke_m", stroke_val, 0.15, 1.20, 0.05)

		_content_vbox.add_child(HSeparator.new())
		_add_joint_section("Unión Base (Abajo):", "base", settings)
		_add_joint_section("Unión Punta (Arriba):", "tip", settings)
	elif PartData.is_fluid_tank(_cfg.part_type):
		var settings: Dictionary = _graph.call("get_part_settings", _cfg.position) if (_graph != null and _graph.has_method("get_part_settings")) else {}
		var fluid_type: String = str(settings.get("fluid_type", "water"))
		var h := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = "Fluido:"
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(lbl)
		var opt := OptionButton.new()
		opt.add_item("💧 Agua", 0)
		opt.add_item("⛽ Combustible", 1)
		opt.selected = 1 if fluid_type == "fuel" else 0
		opt.item_selected.connect(func(idx: int) -> void:
			if _graph != null and _cfg != null:
				var sel_fluid: String = "fuel" if idx == 1 else "water"
				_graph.call("set_part_setting", _cfg.position, "fluid_type", sel_fluid)
				if "hose_links" in _graph:
					var new_pt: int = 1 if sel_fluid == "fuel" else 5 # FLUID_FUEL=1, FLUID_WATER=5
					for hlink in _graph.hose_links:
						if hlink is Dictionary and (hlink.get("a") == _cfg.position or hlink.get("b") == _cfg.position):
							hlink["port_type"] = new_pt
		)
		h.add_child(opt)
		_content_vbox.add_child(h)
	elif PartData.is_suspension(_cfg.part_type):
		var settings: Dictionary = _graph.call("get_part_settings", _cfg.position) if (_graph != null and _graph.has_method("get_part_settings")) else {}
		var specs: Dictionary = PartData.get_suspension_specs(_cfg.part_type)
		_add_spin_row("Recorrido (m):", "travel_m", float(settings.get("travel_m", specs["travel"])), 0.08, 0.40, 0.02)
		_add_spin_row("Rigidez (N/m):", "stiffness", float(settings.get("stiffness", specs["stiffness"])), 800.0, 4500.0, 100.0)
		_add_spin_row("Amortiguación:", "damping", float(settings.get("damping", specs["damping"])), 60.0, 400.0, 10.0)
	else:
		var info := Label.new()
		info.text = "Este bloque no tiene ajustes configurables."
		info.modulate = Color(0.75, 0.75, 0.80)
		_content_vbox.add_child(info)

func _add_spin_row(label_text: String, key: String, val: float, min_v: float, max_v: float, step_v: float) -> void:
	var h := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(lbl)
	var sb := SpinBox.new()
	sb.min_value = min_v
	sb.max_value = max_v
	sb.step = step_v
	sb.value = val
	sb.value_changed.connect(func(v: float) -> void:
		if _graph != null and _cfg != null:
			_graph.call("set_part_setting", _cfg.position, key, v)
	)
	h.add_child(sb)
	_content_vbox.add_child(h)

func _add_joint_section(title_text: String, prefix: String, settings: Dictionary) -> void:
	var jtype: String = str(settings.get(prefix + "_joint", "none"))
	var h := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = title_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(lbl)

	var opt := OptionButton.new()
	opt.add_item("Rígido", 0)
	opt.add_item("HingeJoint", 1)
	opt.add_item("ConeTwist", 2)
	opt.selected = 1 if jtype == "hinge" else (2 if jtype == "conetwist" else 0)
	opt.item_selected.connect(func(idx: int) -> void:
		var val: String = "hinge" if idx == 1 else ("conetwist" if idx == 2 else "none")
		if _graph != null and _cfg != null:
			_graph.call("set_part_setting", _cfg.position, prefix + "_joint", val)
			_populate_fields()
	)
	h.add_child(opt)
	_content_vbox.add_child(h)

	if jtype == "hinge":
		var ax: String = str(settings.get(prefix + "_axis", "X"))
		var h_ax := HBoxContainer.new()
		var l_ax := Label.new()
		l_ax.text = "  Eje Bisagra:"
		l_ax.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h_ax.add_child(l_ax)
		var o_ax := OptionButton.new()
		o_ax.add_item("X", 0)
		o_ax.add_item("Z", 1)
		o_ax.selected = 1 if ax == "Z" else 0
		o_ax.item_selected.connect(func(i: int) -> void:
			if _graph != null and _cfg != null:
				_graph.call("set_part_setting", _cfg.position, prefix + "_axis", "Z" if i == 1 else "X")
		)
		h_ax.add_child(o_ax)
		_content_vbox.add_child(h_ax)
		_add_spin_row("  Rotación (°):", prefix + "_angle", float(settings.get(prefix + "_angle", 45.0)), 5.0, 180.0, 5.0)
	elif jtype == "conetwist":
		_add_spin_row("  Cabeceo (°):", prefix + "_angle", float(settings.get(prefix + "_angle", 20.0)), 5.0, 60.0, 5.0)

func _add_key_row(label_text: String, field_key: String, current_val: String) -> void:
	var h := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(110, 28)
	btn.text = "[ %s ]" % current_val
	btn.pressed.connect(func() -> void:
		_listening_key_field = field_key
		_listening_btn = btn
		btn.text = "Pulsa tecla..."
	)
	h.add_child(btn)
	_content_vbox.add_child(h)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ek := event as InputEventKey
		if ek.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()
			return
		if not _listening_key_field.is_empty():
			var key_name: String = OS.get_keycode_string(ek.physical_keycode if ek.keycode == 0 else ek.keycode)
			if not key_name.is_empty() and _graph != null and _cfg != null:
				_graph.call("set_part_setting", _cfg.position, _listening_key_field, key_name)
			if _listening_btn != null:
				_listening_btn.text = "[ %s ]" % key_name
			_listening_key_field = ""
			_listening_btn = null
			get_viewport().set_input_as_handled()
