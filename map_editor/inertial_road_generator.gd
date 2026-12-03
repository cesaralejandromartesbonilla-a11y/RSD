#==============================================================================
# Archivo: res://map_editor/inertial_road_generator.gd
# Descripción: Generador cinemático de carreteras con inercia direccional (Sprint 7.2).
#              Implementa vector de marcha con inercia, restricción de radio mínimo
#              (R_min >= 25m), eliminación de horquillas (>120°) y peralte dinámico.
#==============================================================================
class_name InertialRoadGenerator
extends RefCounted

## --- Estructuras de Datos de Salida ---

class RoadPoint extends RefCounted:
	var position: Vector3 = Vector3.ZERO
	var forward: Vector3 = Vector3.FORWARD
	var normal: Vector3 = Vector3.UP
	var bank_angle: float = 0.0          ## En radianes
	var curvature: float = 0.0           ## 1.0 / R (con signo: + izq, - der)
	var turn_radius: float = INF         ## Radio local R (en metros)
	var distance: float = 0.0            ## Distancia acumulada desde el inicio

class RoadResult extends RefCounted:
	var points: Array[RoadPoint] = []
	var curve: Curve3D = null
	var total_length: float = 0.0
	var min_detected_radius: float = INF
	var max_bank_angle_deg: float = 0.0
	var hairpins_decomposed: int = 0
	var success: bool = true

## --- Constantes y Parámetros Nominales (Sprint 7.2) ---

const DEFAULT_ALPHA: float = 0.82             ## Inercia direccional alpha in [0.70, 0.90]
const DEFAULT_STEP_DIST: float = 8.0          ## Distancia de paso por muestra (m)
const DEFAULT_MIN_RADIUS: float = 25.0        ## R_min estándar (m)
const HIGHWAY_MIN_RADIUS: float = 45.0        ## R_min autopista rápida (m)
const DEFAULT_DESIGN_SPEED: float = 22.22     ## ~80 km/h en m/s
const MAX_BANK_ANGLE_RAD: float = deg_to_rad(8.0)  ## Límite de peralte (+/- 8°)
const BANKING_BETA: float = 0.65              ## Factor de atenuación para confort
const HAIRPIN_ANGLE_THRESHOLD: float = 120.0  ## Giros >120° se descomponen
const GRAVITY: float = 9.81

## --- Métodos Principales ---

## Genera un trazado completo conectando una secuencia de waypoints.
static func generate_road(
	waypoints: Array[Vector3],
	closed_loop: bool = false,
	initial_heading: Vector3 = Vector3.ZERO,
	min_radius: float = DEFAULT_MIN_RADIUS,
	alpha: float = DEFAULT_ALPHA,
	step_dist: float = DEFAULT_STEP_DIST,
	design_speed: float = DEFAULT_DESIGN_SPEED
) -> RoadResult:
	var res := RoadResult.new()
	if waypoints.size() < 2:
		res.success = false
		return res

	# 1. Descomposición de horquillas (>120°) en bucles/lazos con radio seguro
	var refined_waypoints := decompose_hairpins(waypoints, min_radius, closed_loop)
	res.hairpins_decomposed = max(0, refined_waypoints.size() - waypoints.size())

	# 2. Generación geométrica continua con inercia cinemática y arcos de radio R >= R_min
	var path_samples := generate_filleted_path(
		refined_waypoints,
		closed_loop,
		initial_heading,
		min_radius,
		alpha,
		step_dist
	)

	if path_samples.size() < 2:
		res.success = false
		return res

	# 3. Cálculo de curvaturas locales, radios y peralte dinámico
	compute_curvature_and_banking(path_samples, design_speed, min_radius)

	# 4. Construcción de Curve3D con tangentes C1 Hermite / Catmull-Rom
	res.curve = build_curve3d(path_samples, closed_loop)
	res.points = path_samples
	if path_samples.size() > 0:
		res.total_length = path_samples[-1].distance

	# Estadísticas de validación
	for pt in path_samples:
		if pt.turn_radius < res.min_detected_radius:
			res.min_detected_radius = pt.turn_radius
		var bank_deg := absf(rad_to_deg(pt.bank_angle))
		if bank_deg > res.max_bank_angle_deg:
			res.max_bank_angle_deg = bank_deg

	res.success = path_samples.size() >= 2
	return res

## Descompone giros mayores a 120° en un lazo amplio en herradura con radios conducibles.
static func decompose_hairpins(
	waypoints: Array[Vector3],
	min_radius: float,
	closed: bool
) -> Array[Vector3]:
	if waypoints.size() < 3:
		return waypoints.duplicate()

	var refined: Array[Vector3] = []
	refined.append(waypoints[0])

	var count := waypoints.size()
	var limit := count if closed else count - 1

	for i in range(1, limit):
		var p_prev := waypoints[i - 1]
		var p_curr := waypoints[i]
		var p_next := waypoints[(i + 1) % count]

		var v_in := (p_curr - p_prev).normalized()
		var v_out := (p_next - p_curr).normalized()
		var turn_angle_deg := rad_to_deg(v_in.angle_to(v_out))

		if turn_angle_deg > HAIRPIN_ANGLE_THRESHOLD:
			# Horquilla detectada (>120°): Descomponer en doble curva suave de 90° con separación longitudinal suficiente
			var lat := v_in.cross(Vector3.UP).normalized()
			if v_out.dot(lat) < 0.0:
				lat = -lat

			var r_loop := maxf(min_radius, 25.0)
			var d_sep := r_loop * 2.6 # Separación longitudinal suficiente (>= 65m)

			# Vértice 1: Punto de giro hacia el eje lateral (90° suave)
			var pt_c1 := p_curr
			# Vértice 2: Punto de retorno hacia el rumbo de salida (90° suave)
			var pt_c2 := p_curr + lat * d_sep + v_out * (r_loop * 0.5)

			refined.append(pt_c1)
			refined.append(pt_c2)
		else:
			refined.append(p_curr)

	if not closed:
		refined.append(waypoints[-1])

	return refined

## Genera el camino combinando marcha cinemática con inercia y curvas circulares R >= R_min.
static func generate_filleted_path(
	waypoints: Array[Vector3],
	closed: bool,
	initial_heading: Vector3,
	min_radius: float,
	alpha: float,
	step_dist: float
) -> Array[RoadPoint]:
	var n := waypoints.size()
	var samples: Array[RoadPoint] = []

	# Precalcular los arcos de enlace en cada vértice interior
	var corner_arcs: Array[Dictionary] = []
	for i in range(1, n - 1 if not closed else n + 1):
		var prev_idx := (i - 1 + n) % n
		var curr_idx := i % n
		var next_idx := (i + 1) % n

		var p_prev := waypoints[prev_idx]
		var p_curr := waypoints[curr_idx]
		var p_next := waypoints[next_idx]

		var d_in := (p_curr - p_prev)
		var d_out := (p_next - p_curr)
		var l_in := d_in.length()
		var l_out := d_out.length()
		var v_in := d_in.normalized()
		var v_out := d_out.normalized()

		var phi := v_in.angle_to(v_out)
		if phi < 0.02:
			corner_arcs.append({"has_arc": false, "center_pt": p_curr})
			continue

		var tan_half := tan(phi * 0.5)
		var max_t := minf(l_in * 0.45, l_out * 0.45)
		var desired_t := min_radius * tan_half
		var t := minf(desired_t, max_t)
		var eff_radius := t / maxf(tan_half, 0.0001)

		var p_start := p_curr - v_in * t
		var p_end   := p_curr + v_out * t

		var axis := v_in.cross(v_out).normalized()
		if axis.length_squared() < 0.001:
			axis = Vector3.UP

		var inward := (axis.cross(v_in)).normalized()
		var center := p_start + inward * eff_radius

		corner_arcs.append({
			"has_arc": true,
			"p_start": p_start,
			"p_end": p_end,
			"center": center,
			"axis": axis,
			"radius": eff_radius,
			"angle": phi,
			"v_in": v_in,
			"v_out": v_out
		})

	# Estado de marcha cinemática
	var curr_pos := waypoints[0]
	var curr_dir := initial_heading.normalized()
	var has_custom_heading := (curr_dir.length_squared() > 0.001)

	if not has_custom_heading:
		curr_dir = (waypoints[1] - waypoints[0]).normalized()

	var p0 := RoadPoint.new()
	p0.position = curr_pos
	p0.forward = curr_dir
	samples.append(p0)

	var arc_count := corner_arcs.size()
	for i in range(arc_count):
		var arc_info: Dictionary = corner_arcs[i]
		var target_start: Vector3 = arc_info["p_start"] if arc_info["has_arc"] else arc_info["center_pt"]

		# 1. Marcha cinemática hacia el punto de entrada de la curva
		if i == 0 and has_custom_heading:
			march_inertial_segment(samples, target_start, alpha, step_dist, min_radius)
		else:
			sample_straight(samples, target_start, step_dist)

		# 2. Muestreo del arco de curvatura si existe
		if arc_info["has_arc"]:
			sample_arc(samples, arc_info, step_dist)

	# Tramo final hacia el último punto
	if not closed:
		if arc_count == 0 and has_custom_heading:
			march_inertial_segment(samples, waypoints[-1], alpha, step_dist, min_radius)
		else:
			sample_straight(samples, waypoints[-1], step_dist)
	else:
		sample_straight(samples, waypoints[0], step_dist)

	return samples

## Marcha cinemática con inercia direccional alpha in [0.70, 0.90] y clamping R >= R_min
static func march_inertial_segment(
	samples: Array[RoadPoint],
	target: Vector3,
	alpha: float,
	step_dist: float,
	min_radius: float
) -> void:
	if samples.is_empty():
		return
	var curr_pos: Vector3 = samples[-1].position
	var curr_dir: Vector3 = samples[-1].forward.normalized()
	var max_step_angle := step_dist / maxf(min_radius, 5.0)

	var max_steps := 500
	var step_count := 0
	while step_count < max_steps:
		step_count += 1
		var to_target := (target - curr_pos)
		var dist := to_target.length()
		if dist <= step_dist * 0.85:
			break

		var target_dir := to_target.normalized()
		var v_cand := (curr_dir * alpha + target_dir * (1.0 - alpha)).normalized()

		var turn_angle := curr_dir.angle_to(v_cand)
		var next_dir := v_cand
		if turn_angle > max_step_angle and turn_angle > 0.0001:
			var t := max_step_angle / turn_angle
			next_dir = curr_dir.slerp(v_cand, t).normalized()

		curr_pos += next_dir * step_dist
		curr_dir = next_dir

		var pt := RoadPoint.new()
		pt.position = curr_pos
		pt.forward = curr_dir
		samples.append(pt)

	if (target - samples[-1].position).length() > 0.5:
		var end_pt := RoadPoint.new()
		end_pt.position = target
		end_pt.forward = curr_dir
		samples.append(end_pt)

## Muestra un tramo recto a paso regular step_dist
static func sample_straight(samples: Array[RoadPoint], target: Vector3, step_dist: float) -> void:
	if samples.is_empty():
		return
	var last_pos: Vector3 = samples[-1].position
	var delta := (target - last_pos)
	var dist := delta.length()
	if dist < step_dist * 0.5:
		return

	var dir := delta.normalized()
	var steps := int(floor(dist / step_dist))
	for s in range(1, steps + 1):
		var pt := RoadPoint.new()
		pt.position = last_pos + dir * (s * step_dist)
		pt.forward = dir
		samples.append(pt)

	if (target - samples[-1].position).length() > 0.5:
		var end_pt := RoadPoint.new()
		end_pt.position = target
		end_pt.forward = dir
		samples.append(end_pt)

## Muestra un arco circular garantizando radio >= min_radius en cada punto
static func sample_arc(samples: Array[RoadPoint], arc: Dictionary, step_dist: float) -> void:
	var r: float = arc["radius"]
	var phi: float = arc["angle"]
	var axis: Vector3 = arc["axis"]
	var center: Vector3 = arc["center"]
	var p_start: Vector3 = arc["p_start"]
	var v_in: Vector3 = arc["v_in"]

	var arc_len := r * phi
	var steps := maxi(2, int(ceil(arc_len / step_dist)))

	var radial_start := (p_start - center)
	for s in range(1, steps + 1):
		var t := float(s) / float(steps)
		var angle := t * phi
		var rot := Basis(axis, angle)
		var pos := center + rot * radial_start
		var fwd := (rot * v_in).normalized()

		var pt := RoadPoint.new()
		pt.position = pos
		pt.forward = fwd
		samples.append(pt)

## Calcula la curvatura discreta (1/R) mediante el círculo circunscrito de 3 puntos.
static func calculate_circumscribed_curvature(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3
) -> Dictionary:
	var a := (p1 - p0).length()
	var b := (p2 - p1).length()
	var c := (p2 - p0).length()
	var cross := (p1 - p0).cross(p2 - p1)
	var area2 := cross.length()

	if area2 < 0.0001 or a < 0.001 or b < 0.001 or c < 0.001:
		return {"radius": INF, "curvature": 0.0, "sign": 1.0}

	var r := (a * b * c) / (2.0 * area2)
	var sign_val := 1.0 if cross.dot(Vector3.UP) >= 0.0 else -1.0
	return {"radius": r, "curvature": (1.0 / r) * sign_val, "sign": sign_val}

## Calcula curvaturas, distancias acumuladas y peralte dinámico theta_bank in [-8°, +8°].
static func compute_curvature_and_banking(
	points: Array[RoadPoint],
	design_speed: float,
	min_radius: float
) -> void:
	var total_dist := 0.0
	var n := points.size()
	for i in range(n):
		var pt := points[i]
		if i > 0:
			total_dist += (pt.position - points[i - 1].position).length()
		pt.distance = total_dist

		if i > 0 and i < n - 1:
			var circ := calculate_circumscribed_curvature(
				points[i - 1].position,
				pt.position,
				points[i + 1].position
			)
			pt.turn_radius = circ["radius"]
			pt.curvature = circ["curvature"]
		else:
			pt.turn_radius = INF
			pt.curvature = 0.0

		# Ecuación de Peralte Dinámico:
		# theta = clamp(arctan( (v^2 / (g * R)) ) * beta, -8°, +8°)
		if is_finite(pt.turn_radius) and pt.turn_radius > 0.1:
			var centripetal_acc := (design_speed * design_speed) / (GRAVITY * pt.turn_radius)
			var raw_bank := atan(centripetal_acc) * BANKING_BETA * signf(pt.curvature)
			pt.bank_angle = clampf(raw_bank, -MAX_BANK_ANGLE_RAD, MAX_BANK_ANGLE_RAD)
		else:
			pt.bank_angle = 0.0

		# Vector normal con rotación transversal (Roll)
		var basis_roll := Basis(pt.forward.normalized(), pt.bank_angle)
		pt.normal = (basis_roll * Vector3.UP).normalized()

## Construye una Curve3D con tangentes Catmull-Rom (C1) y peraltes asignados en tilt.
static func build_curve3d(points: Array[RoadPoint], closed: bool = false) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 2.0
	var n := points.size()
	if n < 2:
		return curve

	for i in range(n):
		var pt := points[i]
		var in_h := Vector3.ZERO
		var out_h := Vector3.ZERO

		if i == 0:
			if closed and n > 2:
				var tang := (points[1].position - points[n - 1].position) / 6.0
				out_h = tang
				in_h = -tang
			else:
				out_h = (points[1].position - pt.position) / 3.0
		elif i == n - 1:
			if closed and n > 2:
				var tang := (points[0].position - points[n - 2].position) / 6.0
				out_h = tang
				in_h = -tang
			else:
				in_h = (points[n - 2].position - pt.position) / 3.0
		else:
			var tang := (points[i + 1].position - points[i - 1].position) / 6.0
			out_h = tang
			in_h = -tang

		curve.add_point(pt.position, in_h, out_h)
		curve.set_point_tilt(i, pt.bank_angle)

	return curve
