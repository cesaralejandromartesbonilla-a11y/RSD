## radial_orientation_menu.gd
## Menú radial de rotación 3D referencial para RSD (inspirado en ruedas de selección circular).
## Se activa manteniendo presionada la tecla [R].
## Dispone 6 sectores para rotación incremental de 90° en los 3 ejes ortogonales:
##   - Eje X (Pitch): Arriba (+90°) / Abajo (-90°)
##   - Eje Y (Yaw): Derecha (+90°) / Izquierda (-90°)
##   - Eje Z (Roll): Rodar Horario (+90°) / Rodar Antihorario (-90°)
## y un círculo central para reiniciar orientación o ciclar el Roll axial rápido.

class_name RadialOrientationMenu
extends Control

const PartConfig = preload("res://core/part_config.gd")

signal orientation_selected(direction: int)
signal referential_rotated(action: int, new_dir: int, new_rot: int)
signal preview_changed(prev_dir: int, prev_rot: int)
signal roll_toggled()
signal reset_orientation_requested()
signal menu_closed()

# ─── Configuración geométrica y de render ──────────────────────────────────────
@export var outer_radius: float = 190.0
@export var inner_radius: float = 80.0
@export var center_radius: float = 70.0

# ─── Colores del menú (estética oscura con iluminación cian/verde) ─────────────
const COLOR_BG := Color(0.08, 0.09, 0.11, 0.94)
const COLOR_SECTOR := Color(0.12, 0.14, 0.17, 0.90)
const COLOR_SECTOR_HOVER := Color(0.16, 0.28, 0.25, 0.95)
const COLOR_BORDER := Color(0.25, 0.28, 0.33, 0.85)
const COLOR_BORDER_HOVER := Color(0.35, 0.85, 0.60, 1.0)
const COLOR_TEXT := Color(0.88, 0.90, 0.92)
const COLOR_TEXT_HOVER := Color(0.40, 1.0, 0.70)
const COLOR_CENTER := Color(0.07, 0.08, 0.10, 0.96)
const COLOR_CENTER_BORDER := Color(0.30, 0.35, 0.42, 0.9)

# ─── Definición de los 6 sectores (ángulos a 60° cada uno) ────────────────────
# Mapeo referencial en 3 ejes:
#   Sector 0 (-90° / Arriba): Pitch +90° ↑ (Cabeceo Arriba)
#   Sector 1 (-30° / Arriba-Der): Roll +90° ↻ (Rodar Horario)
#   Sector 2 (+30° / Abajo-Der): Yaw +90° → (Guiñada Derecha)
#   Sector 3 (+90° / Abajo): Pitch -90° ↓ (Cabeceo Abajo)
#   Sector 4 (+150° / Abajo-Izq): Yaw -90° ← (Guiñada Izquierda)
#   Sector 5 (+210° / Arriba-Izq): Roll -90° ↺ (Rodar Antihorario)
const SECTORS_DATA: Array[Dictionary] = [
	{ "action": PartConfig.ReferentialRotationAction.PITCH_UP,   "angle_deg": -90.0, "label": "ARRIBA",    "sub": "Pitch +90° ↑" },
	{ "action": PartConfig.ReferentialRotationAction.ROLL_CW,    "angle_deg": -30.0, "label": "RODAR ↻",   "sub": "Roll +90° ↻" },
	{ "action": PartConfig.ReferentialRotationAction.YAW_RIGHT,  "angle_deg":  30.0, "label": "DERECHA",   "sub": "Yaw +90° →" },
	{ "action": PartConfig.ReferentialRotationAction.PITCH_DOWN, "angle_deg":  90.0, "label": "ABAJO",     "sub": "Pitch -90° ↓" },
	{ "action": PartConfig.ReferentialRotationAction.YAW_LEFT,   "angle_deg": 150.0, "label": "IZQUIERDA", "sub": "Yaw -90° ←" },
	{ "action": PartConfig.ReferentialRotationAction.ROLL_CCW,   "angle_deg": 210.0, "label": "RODAR ↺",   "sub": "Roll -90° ↺" },
]

var active_direction: int = 0
var active_rotation: int = 0
var hovered_sector: int = -1
var hovered_center: bool = false
var _menu_center: Vector2 = Vector2.ZERO
var _is_open: bool = false
var _open_time: float = 0.0
var _last_hovered_action: int = -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	visible = false

func is_menu_open() -> bool:
	return _is_open

func open_menu(pos: Vector2, current_dir: int, current_rot: int) -> void:
	_is_open = true
	_open_time = Time.get_ticks_msec() / 1000.0
	active_direction = current_dir
	active_rotation = current_rot
	_menu_center = pos
	hovered_sector = -1
	hovered_center = false
	_last_hovered_action = -1
	visible = true
	queue_redraw()

func apply_referential_action(action: int) -> Vector2i:
	var nxt: Vector2i = PartConfig.rotate_referential(active_direction, active_rotation, action)
	active_direction = nxt.x
	active_rotation = nxt.y
	referential_rotated.emit(action, active_direction, active_rotation)
	orientation_selected.emit(active_direction)
	queue_redraw()
	return nxt

func reset_orientation() -> void:
	active_direction = 0
	active_rotation = 0
	reset_orientation_requested.emit()
	orientation_selected.emit(active_direction)
	queue_redraw()

func close_menu() -> Vector2i:
	if not _is_open:
		return Vector2i(active_direction, active_rotation)
	_is_open = false
	visible = false
	menu_closed.emit()

	# Si el usuario soltó [R] sobre un sector, confirma ese paso de rotación
	if hovered_sector >= 0 and hovered_sector < SECTORS_DATA.size():
		var act: int = int(SECTORS_DATA[hovered_sector]["action"])
		apply_referential_action(act)

	queue_redraw()
	return Vector2i(active_direction, active_rotation)

func _input(event: InputEvent) -> void:
	if not _is_open:
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_update_hover(mm.position)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if hovered_center:
				# Clic en centro: restablece orientación base o cicla roll
				active_rotation = (active_rotation + 1) % 4
				roll_toggled.emit()
				queue_redraw()
			elif hovered_sector >= 0 and hovered_sector < SECTORS_DATA.size():
				# Clic en un sector mientras se mantiene [R]: aplica un paso incremental de 90°
				var act: int = int(SECTORS_DATA[hovered_sector]["action"])
				apply_referential_action(act)

func _update_hover(mouse_pos: Vector2) -> void:
	var diff: Vector2 = mouse_pos - _menu_center
	var dist: float = diff.length()

	if dist <= center_radius:
		hovered_center = true
		hovered_sector = -1
		return

	hovered_center = false
	if dist < inner_radius or dist > outer_radius + 20.0:
		hovered_sector = -1
		return

	# Calcular ángulo continuo y mapear al sector más cercano
	var rad: float = diff.angle()
	var deg: float = rad_to_deg(rad)
	hovered_sector = _find_sector_for_angle(deg)

	if hovered_sector >= 0 and hovered_sector < SECTORS_DATA.size():
		var act: int = int(SECTORS_DATA[hovered_sector]["action"])
		if act != _last_hovered_action:
			_last_hovered_action = act
			var preview: Vector2i = PartConfig.rotate_referential(active_direction, active_rotation, act)
			preview_changed.emit(preview.x, preview.y)

func _find_sector_for_angle(angle_deg: float) -> int:
	while angle_deg > 180.0: angle_deg -= 360.0
	while angle_deg <= -180.0: angle_deg += 360.0

	var best_idx: int = -1
	var min_diff: float = 999.0
	for i in SECTORS_DATA.size():
		var s_deg: float = float(SECTORS_DATA[i]["angle_deg"])
		var diff: float = absf(angle_deg - s_deg)
		if diff > 180.0:
			diff = 360.0 - diff
		if diff < min_diff:
			min_diff = diff
			best_idx = i
	return best_idx

func _draw() -> void:
	if not _is_open:
		return

	var center: Vector2 = _menu_center
	var font: Font = get_theme_default_font()
	var font_size: int = 13

	# 1. Dibujar sombra exterior
	draw_circle(center, outer_radius + 8.0, Color(0.0, 0.0, 0.0, 0.40))

	# 2. Dibujar los 6 sectores referenciales
	for i in SECTORS_DATA.size():
		var data: Dictionary = SECTORS_DATA[i]
		var angle_center_rad: float = deg_to_rad(float(data["angle_deg"]))
		var half_arc_rad: float = deg_to_rad(30.0) # 60° / 2 = 30°

		var is_hover: bool = (hovered_sector == i)
		var bg_color: Color = COLOR_SECTOR_HOVER if is_hover else COLOR_SECTOR
		var border_col: Color = COLOR_BORDER_HOVER if is_hover else COLOR_BORDER

		# Polígono de segmento de anillo
		_draw_ring_sector(
			center,
			inner_radius + 3.0,
			outer_radius,
			angle_center_rad - half_arc_rad,
			angle_center_rad + half_arc_rad,
			bg_color,
			border_col
		)

		# Posición de texto centrada en el sector
		var text_dist: float = (inner_radius + outer_radius) * 0.5
		var text_pos: Vector2 = center + Vector2(cos(angle_center_rad), sin(angle_center_rad)) * text_dist

		var label_str: String = data["label"]
		var sub_str: String = data["sub"]
		var txt_col: Color = COLOR_TEXT_HOVER if is_hover else COLOR_TEXT

		var l_size: Vector2 = font.get_string_size(label_str, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		draw_string(font, text_pos + Vector2(-l_size.x * 0.5, -2.0), label_str, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size, txt_col)

		var s_size: Vector2 = font.get_string_size(sub_str, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
		draw_string(font, text_pos + Vector2(-s_size.x * 0.5, 13.0), sub_str, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, txt_col.darkened(0.2))

	# 3. Dibujar círculo central translúcido / despejado para previsualización 3D en tiempo real
	var c_bg: Color = Color(0.12, 0.22, 0.18, 0.35) if hovered_center else Color(0.06, 0.08, 0.10, 0.10)
	var c_border: Color = COLOR_BORDER_HOVER if hovered_center else COLOR_CENTER_BORDER

	draw_circle(center, center_radius, c_bg)
	draw_arc(center, center_radius, 0.0, TAU, 48, c_border, 1.8, true)
	draw_arc(center, inner_radius, 0.0, TAU, 48, Color(COLOR_BORDER.r, COLOR_BORDER.g, COLOR_BORDER.b, 0.35), 1.0, true)

	# Marcas de retícula sutiles en los 4 puntos cardinales del círculo central
	for a_deg in [0.0, 90.0, 180.0, 270.0]:
		var a_rad: float = deg_to_rad(a_deg)
		var dir_v := Vector2(cos(a_rad), sin(a_rad))
		draw_line(center + dir_v * (center_radius - 7.0), center + dir_v * center_radius, c_border, 1.5, true)

	# Badge de ROLL compacto en la parte inferior del hueco central, dejando el centro libre para el bloque 3D
	var badge_pos: Vector2 = center + Vector2(0.0, center_radius * 0.62)
	var rot_badge_text := "↺ ROLL [Q]: %d°" % (active_rotation * 90)
	var b_size := font.get_string_size(rot_badge_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
	draw_rect(Rect2(badge_pos + Vector2(-b_size.x * 0.5 - 7, -10), Vector2(b_size.x + 14, 16)), Color(0.06, 0.08, 0.10, 0.75), true, 4.0)
	draw_rect(Rect2(badge_pos + Vector2(-b_size.x * 0.5 - 7, -10), Vector2(b_size.x + 14, 16)), c_border, false, 1.0, 4.0)
	var deg_col: Color = Color(0.35, 1.0, 0.7) if hovered_center else Color(0.85, 0.92, 0.95)
	draw_string(font, badge_pos + Vector2(-b_size.x * 0.5, 2.0), rot_badge_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 10, deg_col)

	# Punto de pivote central sutil
	draw_circle(center, 2.0, Color(0.4, 0.8, 0.6, 0.40))

func _draw_ring_sector(
	center: Vector2,
	r_in: float,
	r_out: float,
	angle_start: float,
	angle_end: float,
	fill_color: Color,
	border_color: Color
) -> void:
	var segments: int = 12
	var points: PackedVector2Array = []

	for s in range(segments + 1):
		var t: float = float(s) / float(segments)
		var a: float = lerpf(angle_start, angle_end, t)
		points.append(center + Vector2(cos(a), sin(a)) * r_out)

	for s in range(segments, -1, -1):
		var t: float = float(s) / float(segments)
		var a: float = lerpf(angle_start, angle_end, t)
		points.append(center + Vector2(cos(a), sin(a)) * r_in)

	if points.size() >= 3:
		draw_colored_polygon(points, fill_color)
		for i in range(points.size()):
			var p1: Vector2 = points[i]
			var p2: Vector2 = points[(i + 1) % points.size()]
			draw_line(p1, p2, border_color, 1.2, true)
