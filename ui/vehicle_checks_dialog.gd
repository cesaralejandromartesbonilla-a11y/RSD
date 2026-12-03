## vehicle_checks_dialog.gd
## Panel flotante de Chequeos Técnicos e Inspección de Transmisión Mecánica para RSD.
## Se abre y cierra con la tecla [X] o mediante botón en el HUD.

class_name VehicleChecksDialog
extends CanvasLayer

signal dialog_closed()

var _panel: PanelContainer
var _powertrain_label: Label
var _motors_label: Label
var _wheels_label: Label
var _integrity_label: Label
var _aero_label: Label
var _status_summary_label: Label

var VehicleGraph: Node = null
var _build_mode: Node = null

func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()

func set_build_mode(bm: Node) -> void:
	_build_mode = bm
	if bm != null and bm.get("VehicleGraph") != null:
		VehicleGraph = bm.get("VehicleGraph")

func toggle_dialog() -> bool:
	if visible:
		close()
		return false
	else:
		open()
		return true

func open() -> void:
	refresh_checks()
	visible = true

func close() -> void:
	visible = false
	dialog_closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_X or ke.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(480, 360)
	_panel.offset_left = -240.0
	_panel.offset_top = -180.0
	_panel.offset_right = 240.0
	_panel.offset_bottom = 180.0

	var style_p := StyleBoxFlat.new()
	style_p.bg_color = Color(0.08, 0.09, 0.12, 0.96)
	style_p.border_color = Color(0.35, 0.65, 0.85, 0.8)
	style_p.set_border_width_all(2)
	style_p.set_corner_radius_all(8)
	style_p.shadow_size = 12
	style_p.shadow_color = Color(0, 0, 0, 0.6)
	_panel.add_theme_stylebox_override("panel", style_p)
	root.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# ── Header ────────────────────────────────────────────────────────────────
	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "🔧 CHEQUEOS DEL VEHÍCULO & TRANSMISIÓN"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(0.4, 0.8, 1.0))
	header.add_child(title)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)

	var close_btn := Button.new()
	close_btn.text = "✖ [X]"
	close_btn.custom_minimum_size = Vector2(55, 24)
	close_btn.add_theme_font_size_override("font_size", 11)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	# ── 1. Transmisión Mecánica ───────────────────────────────────────────────
	var pt_title := Label.new()
	pt_title.text = "⚙️ TRANSMISIÓN MECÁNICA"
	pt_title.add_theme_font_size_override("font_size", 11)
	pt_title.add_theme_color_override("font_color", Color(0.9, 0.8, 0.3))
	vbox.add_child(pt_title)

	_powertrain_label = Label.new()
	_powertrain_label.text = "Cargando estado de transmisión..."
	_powertrain_label.add_theme_font_size_override("font_size", 12)
	_powertrain_label.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	vbox.add_child(_powertrain_label)

	_motors_label = Label.new()
	_motors_label.text = "Motores: 0"
	_motors_label.add_theme_font_size_override("font_size", 11)
	_motors_label.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
	vbox.add_child(_motors_label)

	_wheels_label = Label.new()
	_wheels_label.text = "Ruedas conectadas: 0"
	_wheels_label.add_theme_font_size_override("font_size", 11)
	_wheels_label.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
	vbox.add_child(_wheels_label)

	vbox.add_child(HSeparator.new())

	# ── 2. Chequeo de Integridad Estructural ──────────────────────────────────
	var integ_title := Label.new()
	integ_title.text = "🛡️ INTEGRIDAD & REGLAS FÍSICAS"
	integ_title.add_theme_font_size_override("font_size", 11)
	integ_title.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	vbox.add_child(integ_title)

	_integrity_label = Label.new()
	_integrity_label.text = "Verificando chasis..."
	_integrity_label.add_theme_font_size_override("font_size", 11)
	_integrity_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	_integrity_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(_integrity_label)

	vbox.add_child(HSeparator.new())

	# ── 3. Aerodinámica & Peso ────────────────────────────────────────────────
	var aero_title := Label.new()
	aero_title.text = "🌬️ AERODINÁMICA & SILUETA"
	aero_title.add_theme_font_size_override("font_size", 11)
	aero_title.add_theme_color_override("font_color", Color(0.3, 0.85, 0.85))
	vbox.add_child(aero_title)

	_aero_label = Label.new()
	_aero_label.text = "Área frontal y downforce..."
	_aero_label.add_theme_font_size_override("font_size", 11)
	_aero_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	vbox.add_child(_aero_label)

	var sp2 := Control.new()
	sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(sp2)

	_status_summary_label = Label.new()
	_status_summary_label.text = "✅ Todo en orden para conducir [Space]"
	_status_summary_label.add_theme_font_size_override("font_size", 12)
	_status_summary_label.add_theme_color_override("font_color", Color(0.3, 0.95, 0.5))
	_status_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_status_summary_label)

func refresh_checks() -> void:
	if _build_mode == null or VehicleGraph == null:
		return

	var all_cfgs: Array = VehicleGraph.get_all_configs()
	var total_parts: int = all_cfgs.size()

	# Conteo de motores en el chasis
	var motor_count: int = 0
	var motor_torque: float = 0.0
	for c: Variant in all_cfgs:
		var cfg := c as PartConfig
		if cfg != null and PartData.is_motor(cfg.part_type):
			motor_count += 1
			motor_torque += PartData.get_props(cfg.part_type).torque_output

	# 1. Tren motriz
	if _build_mode.has_method("recalculate_powertrain"):
		var res: Variant = _build_mode.call("recalculate_powertrain")
		if res != null:
			var summary_text: String = res.powertrain_summary if res.powertrain_summary != "" else "Sin motor acoplado"
			_powertrain_label.text = summary_text
			_motors_label.text = "⚡ Motores detectados: %d  |  Par Motor: %.0f Nm" % [motor_count, motor_torque]
			var powered_count: int = res.powered_wheel_indices.size()
			_wheels_label.text = "🛞 Ruedas motrices acopladas: %d  |  Par a Rueda: %.0f Nm" % [powered_count, res.total_torque]
			if res.is_overstressed:
				_status_summary_label.text = "⚠️ Sobrecarga mecánica detectada en %d engranaje(s)" % res.overstressed_gears.size()
				_status_summary_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
			elif powered_count == 0:
				_status_summary_label.text = "⚠️ Ruedas desconectadas del motor (sin tracción)"
				_status_summary_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))
			else:
				_status_summary_label.text = "✅ Tren motriz validado — Listo para conducir [Space]"
				_status_summary_label.add_theme_color_override("font_color", Color(0.3, 0.95, 0.5))

	# 2. Integridad de chasis
	var validator_script := load("res://core/vehicle_validator.gd")
	if validator_script != null:
		var check_res: Variant = validator_script.validate(VehicleGraph)
		if check_res != null:
			var has_blocking: bool = check_res.has_blocking_issues()
			if not has_blocking:
				_integrity_label.text = "✅ Chasis conexo al 100% (%d piezas). Seguro de ruedas verificado." % total_parts
				_integrity_label.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
			else:
				var summary_txt: String = check_res.get_summary()
				_integrity_label.text = summary_txt if summary_txt != "" else "⚠️ Problemas de conectividad en el chasis"
				_integrity_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))

	# 3. Aerodinámica
	var aero_val: Variant = _build_mode.get("_aero_validator")
	if aero_val != null:
		aero_val.validate(VehicleGraph)
		var stats: Variant = aero_val.get("stats")
		if stats != null:
			_aero_label.text = "Área: %.2f m²  |  Arrastre Cd: %.2f  |  Downforce Cl: %.2f" % [
				stats.frontal_area_m2, stats.drag_coefficient, stats.downforce_coefficient
			]
