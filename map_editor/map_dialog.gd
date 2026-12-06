## map_dialog.gd
## Diálogo modal de Guardado y Carga de Mapas (.rsdmap + .sqlite) para el Editor de Terreno.
## Interfaz análoga a BlueprintDialog (Modo Construcción de Vehículos).

class_name MapDialog
extends CanvasLayer

signal map_saved(map_name: String)
signal map_loaded(map_name: String)
signal dialog_closed()

const MAPS_DIR: String = "user://maps"

var _overlay: ColorRect
var _tab_container: TabContainer
var _save_name_input: LineEdit
var _save_status_label: Label
var _load_vbox: VBoxContainer
var _toast_label: Label
var _terrain_mode: Node = null

func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false

func set_terrain_mode_node(tm: Node) -> void:
	_terrain_mode = tm

func open_save() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tab_container.current_tab = 0
	_save_name_input.grab_focus()
	_update_save_preview()

func open_load() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tab_container.current_tab = 1
	_refresh_load_list()

func close() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	dialog_closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _build_ui() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(0.0, 0.0, 0.0, 0.75)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(580, 480)
	panel.offset_left = -290.0; panel.offset_right = 290.0
	panel.offset_top = -240.0; panel.offset_bottom = 240.0

	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color(0.08, 0.10, 0.13, 0.98)
	p_style.border_color = Color(0.20, 0.65, 0.50)
	p_style.set_border_width_all(2)
	p_style.set_corner_radius_all(8)
	p_style.content_margin_left = 16.0; p_style.content_margin_right = 16.0
	p_style.content_margin_top = 14.0; p_style.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", p_style)
	add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(main_vbox)

	var header := HBoxContainer.new()
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "🗺️ GESTOR DE MAPAS (.rsdmap)"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.9, 0.96, 1.0))
	header.add_child(title)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(30, 26)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_container.tab_changed.connect(_on_tab_changed)
	main_vbox.add_child(_tab_container)

	_build_save_tab()
	_build_load_tab()

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_color_override("font_color", Color(0.4, 0.95, 0.65))
	_toast_label.text = ""
	main_vbox.add_child(_toast_label)

func _build_save_tab() -> void:
	var tab := VBoxContainer.new()
	tab.name = "💾 Guardar Mapa"
	tab.add_theme_constant_override("separation", 12)
	_tab_container.add_child(tab)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	tab.add_child(name_row)

	var lbl := Label.new()
	lbl.text = "Nombre del mapa:"
	name_row.add_child(lbl)

	_save_name_input = LineEdit.new()
	_save_name_input.text = "mi_mapa"
	_save_name_input.placeholder_text = "Ej: circuito_minero"
	_save_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_name_input.text_submitted.connect(func(_t): _on_save_pressed())
	name_row.add_child(_save_name_input)

	_save_status_label = Label.new()
	_save_status_label.add_theme_color_override("font_color", Color(0.75, 0.85, 0.90))
	_save_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tab.add_child(_save_status_label)

	var btn_save := Button.new()
	btn_save.text = "💾 Guardar Mapa Ahora"
	btn_save.custom_minimum_size = Vector2(0, 38)
	btn_save.pressed.connect(_on_save_pressed)
	tab.add_child(btn_save)

func _build_load_tab() -> void:
	var tab := VBoxContainer.new()
	tab.name = "📂 Cargar Mapa"
	tab.add_theme_constant_override("separation", 8)
	_tab_container.add_child(tab)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(scroll)

	_load_vbox = VBoxContainer.new()
	_load_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_load_vbox)

func _on_tab_changed(idx: int) -> void:
	if idx == 0: _update_save_preview()
	elif idx == 1: _refresh_load_list()

func _update_save_preview() -> void:
	if _save_status_label == null or _terrain_mode == null:
		return
	var eng: String = "Voxel SDF" if _terrain_mode.get("use_voxel_terrain") else "Chunks Clásicos"
	var roads: int = 0
	var rn = _terrain_mode.call("get_road_network")
	if rn: roads = rn.completed_roads.size() + (1 if rn.current_waypoints.size() >= 2 else 0)
	var structs: int = 0
	var st = _terrain_mode.get("_structure_tool")
	if st: structs = st.get_structure_count()
	_save_status_label.text = "Motor: %s | Tramos viales: %d | Estructuras: %d\nSe guardará en %s/<nombre>.rsdmap (+ .sqlite si es Voxel)." % [eng, roads, structs, MAPS_DIR]

func _sanitize_name(raw: String) -> String:
	var s := raw.strip_edges().replace(" ", "_")
	for bad in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", ".."]:
		s = s.replace(bad, "")
	return s if not s.is_empty() else "mapa_sin_titulo"

func _on_save_pressed() -> void:
	if _terrain_mode == null:
		return
	var m_name := _sanitize_name(_save_name_input.text)
	var path := "%s/%s.rsdmap" % [MAPS_DIR, m_name]
	if _terrain_mode.call("save_map", path):
		_toast_label.text = "✅ Guardado: %s.rsdmap" % m_name
		map_saved.emit(m_name)
		_refresh_load_list()
	else:
		_toast_label.text = "❌ Error al guardar el mapa."

func _refresh_load_list() -> void:
	if _load_vbox == null:
		return
	for ch in _load_vbox.get_children():
		_load_vbox.remove_child(ch)
		ch.queue_free()

	DirAccess.make_dir_recursive_absolute(MAPS_DIR)
	var dir := DirAccess.open(MAPS_DIR)
	if dir == null:
		return
	var files: Array[String] = []
	dir.list_dir_begin()
	var fn := dir.get_next()
	while fn != "":
		if not dir.current_is_dir() and fn.ends_with(".rsdmap"):
			files.append(fn)
		fn = dir.get_next()
	dir.list_dir_end()
	files.sort()

	if files.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No hay mapas guardados en %s todavía." % MAPS_DIR
		empty_lbl.add_theme_color_override("font_color", Color(0.65, 0.70, 0.75))
		_load_vbox.add_child(empty_lbl)
		return

	for file_name in files:
		_load_vbox.add_child(_make_map_row(file_name))

func _make_map_row(file_name: String) -> Control:
	var full_path := "%s/%s" % [MAPS_DIR, file_name]
	var info_str := _read_map_summary(full_path)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var lbl := Label.new()
	lbl.text = "%s  (%s)" % [file_name.get_basename(), info_str]
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)

	var btn_load := Button.new()
	btn_load.text = "📂 Cargar"
	btn_load.pressed.connect(func():
		if _terrain_mode and _terrain_mode.call("load_map", full_path):
			_toast_label.text = "✅ Cargado: %s" % file_name
			map_loaded.emit(file_name.get_basename())
			close()
	)
	row.add_child(btn_load)

	var btn_del := Button.new()
	btn_del.text = "🗑️"
	btn_del.pressed.connect(func():
		DirAccess.remove_absolute(full_path)
		var sq := full_path.get_basename() + ".sqlite"
		if FileAccess.file_exists(sq):
			DirAccess.remove_absolute(sq)
		_toast_label.text = "🗑️ Eliminado: %s" % file_name
		_refresh_load_list()
	)
	row.add_child(btn_del)
	return row

func _read_map_summary(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "?"
	var j := JSON.new()
	if j.parse(f.get_as_text()) == OK and j.data is Dictionary:
		var d: Dictionary = j.data
		var eng := str(d.get("terrain_engine", "chunks"))
		var r_cnt: int = d.get("roads", []).size()
		var s_cnt: int = d.get("structures", []).size()
		return "%s | Vías: %d | Estr: %d" % [eng, r_cnt, s_cnt]
	return "JSON"
