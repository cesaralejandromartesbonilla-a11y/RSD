#==============================================================================
# Archivo: res://driving/race_timer_hud.gd
# Descripción: Cronómetro superior desplegable que baja del borde superior al
#              cruzar una línea de Partida (Area3D) y se detiene al cruzar
#              cualquier línea de Meta (de carretera o estructura).
#==============================================================================
class_name RaceTimerHud
extends CanvasLayer

const MAX_BEST_TIMES: int = 3
const PANEL_HEIGHT: float = 152.0
const HIDDEN_TOP_Y: float = -170.0
const VISIBLE_TOP_Y: float = 14.0
const FINISH_HIDE_DELAY: float = 2.6
const RECORDS_PATH: String = "user://race_records.json"

static var active_instance: RaceTimerHud = null

var _panel: PanelContainer = null
var _time_label: Label = null
var _status_label: Label = null
var _best_label: Label = null
var _telemetry_label: Label = null
var _tween: Tween = null

var _running: bool = false
var _elapsed: float = 0.0
var _best_times: Array[float] = []
var _records_by_track: Dictionary = {} # track_id -> Array[Dictionary]
var _last_start_ms: int = 0

var _active_body: Node3D = null
var _active_track_id: String = ""
var _active_from_road: bool = false
var _last_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false
var _distance_m: float = 0.0
var _max_speed_kmh: float = 0.0
var _last_result: Dictionary = {}

func _ready() -> void:
	layer = 15
	active_instance = self
	load_records()
	_build_ui()

func _exit_tree() -> void:
	if active_instance == self:
		active_instance = null

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "RaceTimerPanel"
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_left = -165.0
	_panel.offset_right = 165.0
	_panel.offset_top = HIDDEN_TOP_Y
	_panel.offset_bottom = HIDDEN_TOP_Y + PANEL_HEIGHT

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.14, 0.92)
	sb.border_color = Color(0.20, 0.85, 0.55, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	_panel.add_child(vbox)

	_status_label = Label.new()
	_status_label.text = "🚦 EN CARRERA"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.72))
	vbox.add_child(_status_label)

	_time_label = Label.new()
	_time_label.text = "00:00.000"
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.add_theme_font_size_override("font_size", 24)
	_time_label.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(_time_label)

	_best_label = Label.new()
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_best_label.add_theme_font_size_override("font_size", 11)
	_best_label.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92, 0.90))
	vbox.add_child(_best_label)

	_telemetry_label = Label.new()
	_telemetry_label.text = ""
	_telemetry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_telemetry_label.add_theme_font_size_override("font_size", 10)
	_telemetry_label.add_theme_color_override("font_color", Color(0.55, 0.88, 0.98, 0.95))
	vbox.add_child(_telemetry_label)
	_refresh_best_label()

func _process(delta: float) -> void:
	if _running:
		_elapsed += delta
		_sample_telemetry()
		if _time_label:
			_time_label.text = format_time(_elapsed)

func _sample_telemetry() -> void:
	if _active_body == null or not is_instance_valid(_active_body):
		return
	if _active_body is RigidBody3D:
		var spd_kmh := (_active_body as RigidBody3D).linear_velocity.length() * 3.6
		if spd_kmh > _max_speed_kmh:
			_max_speed_kmh = spd_kmh
	var cur_pos := _active_body.global_position
	if _has_last_pos:
		var step_d := cur_pos.distance_to(_last_pos)
		if step_d < 50.0:
			_distance_m += step_d
	_last_pos = cur_pos
	_has_last_pos = true

static func on_gate_crossed(gate_type: String, body: Node3D = null, track_id: String = "", from_road: bool = false) -> void:
	if active_instance == null:
		return
	match gate_type:
		"start":
			active_instance.start_timer(body, track_id, from_road)
		"finish":
			active_instance.finish_timer(track_id, from_road)
		"start_finish":
			if active_instance._running and (Time.get_ticks_msec() - active_instance._last_start_ms) > 1500:
				if active_instance._active_track_id == "" or active_instance._active_track_id == track_id:
					active_instance.finish_timer(track_id, from_road)
			active_instance.start_timer(body, track_id, from_road)

func start_timer(body: Node3D = null, track_id: String = "", from_road: bool = false) -> void:
	var now_ms := Time.get_ticks_msec()
	if _running and (now_ms - _last_start_ms) < 800:
		return
	_last_start_ms = now_ms
	_elapsed = 0.0
	_running = true
	_active_body = body
	_active_track_id = track_id
	_active_from_road = from_road
	_distance_m = 0.0
	_max_speed_kmh = 0.0
	_has_last_pos = (body != null and is_instance_valid(body))
	if _has_last_pos:
		_last_pos = body.global_position
	if _time_label:
		_time_label.text = "00:00.000"
	if _status_label:
		_status_label.text = "🚦 EN CARRERA" + (" (VÍA)" if from_road else "")
		_status_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.72))
	if _telemetry_label:
		_telemetry_label.text = ("Tramo vinculado: %s" % track_id) if track_id != "" else ""
	_refresh_best_label()
	_slide_to(VISIBLE_TOP_Y)

func finish_timer(finish_track_id: String = "", finish_from_road: bool = false) -> void:
	if not _running:
		return
	# Si la partida estaba vinculada a una meta concreta, ignorar otras metas.
	if _active_track_id != "" and finish_track_id != _active_track_id:
		return
	_sample_telemetry()
	_running = false
	var avg_speed_kmh := (_distance_m / maxf(_elapsed, 0.001)) * 3.6
	var is_road := _active_from_road or finish_from_road
	var resolved_id := _active_track_id if _active_track_id != "" else finish_track_id
	var rec := {
		"time_s": _elapsed,
		"max_speed_kmh": _max_speed_kmh,
		"distance_m": _distance_m,
		"avg_speed_kmh": avg_speed_kmh,
		"from_road": is_road,
		"track_id": resolved_id,
	}
	_last_result = rec
	var is_best := _record_result(rec)
	if _time_label:
		_time_label.text = format_time(_elapsed)
	_refresh_best_label()
	if _telemetry_label:
		_telemetry_label.text = "Max %.0f km/h | Dist %.0f m | Prom %.0f km/h | %s" % [
			_max_speed_kmh, _distance_m, avg_speed_kmh, ("Carretera" if is_road else "Libre")
		]
	if _status_label:
		_status_label.text = ("🏆 NUEVO RÉCORD" if is_best else "🏁 META")
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	_slide_to(HIDDEN_TOP_Y, FINISH_HIDE_DELAY)

func reset_and_hide() -> void:
	_running = false
	_elapsed = 0.0
	_active_body = null
	_has_last_pos = false
	if _time_label:
		_time_label.text = "00:00.000"
	_slide_to(HIDDEN_TOP_Y)

func is_running() -> bool:
	return _running

func get_elapsed() -> float:
	return _elapsed

func get_best_times() -> Array[float]:
	return _best_times.duplicate()

func get_last_result() -> Dictionary:
	return _last_result.duplicate(true)

func get_records_for_track(track_id: String) -> Array:
	var key := track_id if track_id != "" else "_global"
	return _records_by_track.get(key, []).duplicate(true)

static func get_saved_records_for_track(track_id: String) -> Array:
	if active_instance != null:
		return active_instance.get_records_for_track(track_id)
	if not FileAccess.file_exists(RECORDS_PATH):
		return []
	var f := FileAccess.open(RECORDS_PATH, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		var key := track_id if track_id != "" else "_global"
		var arr = parsed.get(key, [])
		if arr is Array:
			return arr.duplicate(true)
	return []

func _record_result(rec: Dictionary) -> bool:
	var sec := float(rec.get("time_s", INF))
	var tid := str(rec.get("track_id", ""))
	var key := tid if tid != "" else "_global"
	var prev_list: Array = _records_by_track.get(key, [])
	var prev_best := float(prev_list[0].get("time_s", INF)) if not prev_list.is_empty() else INF
	prev_list.append(rec)
	prev_list.sort_custom(func(a, b): return float(a.get("time_s", INF)) < float(b.get("time_s", INF)))
	if prev_list.size() > MAX_BEST_TIMES:
		prev_list.resize(MAX_BEST_TIMES)
	_records_by_track[key] = prev_list

	_best_times.append(sec)
	_best_times.sort()
	if _best_times.size() > MAX_BEST_TIMES:
		_best_times.resize(MAX_BEST_TIMES)
	save_records()
	return sec < prev_best

func save_records() -> void:
	var f := FileAccess.open(RECORDS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_records_by_track))
		f.close()

func load_records() -> void:
	if not FileAccess.file_exists(RECORDS_PATH):
		return
	var f := FileAccess.open(RECORDS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_records_by_track = parsed
		var all_t: Array[float] = []
		for arr in _records_by_track.values():
			if arr is Array:
				for item in arr:
					if item is Dictionary:
						all_t.append(float(item.get("time_s", INF)))
		all_t.sort()
		if all_t.size() > MAX_BEST_TIMES:
			all_t.resize(MAX_BEST_TIMES)
		_best_times = all_t

func _refresh_best_label() -> void:
	if _best_label == null:
		return
	var key := _active_track_id if _active_track_id != "" else "_global"
	var list: Array = _records_by_track.get(key, [])
	var medals: Array[String] = ["🥇", "🥈", "🥉"]
	var lines: Array[String] = []
	for i in range(MAX_BEST_TIMES):
		if i < list.size() and list[i] is Dictionary:
			lines.append("%s %s (%.0f km/h)" % [medals[i], format_time(float(list[i].get("time_s", 0.0))), float(list[i].get("max_speed_kmh", 0.0))])
		elif i < _best_times.size() and key == "_global":
			lines.append("%s %s" % [medals[i], format_time(_best_times[i])])
		else:
			lines.append("%s --:--.---" % medals[i])
	_best_label.text = "\n".join(lines)

func _slide_to(target_y: float, delay: float = 0.0) -> void:
	if _panel == null:
		return
	if is_instance_valid(_tween) and _tween.is_running():
		_tween.kill()
	if is_inside_tree():
		_tween = create_tween()
		_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if delay > 0.0:
			_tween.tween_interval(delay)
		_tween.tween_property(_panel, "offset_top", target_y, 0.30)
		_tween.parallel().tween_property(_panel, "offset_bottom", target_y + PANEL_HEIGHT, 0.30)
	else:
		_panel.offset_top = target_y
		_panel.offset_bottom = target_y + PANEL_HEIGHT

static func format_time(sec: float) -> String:
	var mins := int(sec / 60.0)
	var rem := fmod(sec, 60.0)
	var whole := int(rem)
	var ms := int(roundf((rem - float(whole)) * 1000.0))
	if ms >= 1000:
		ms = 999
	return "%02d:%02d.%03d" % [mins, whole, ms]
