#==============================================================================
# Archivo: res://map_editor/road_v3_builder.gd
# Descripción: Generador vial V3 ("Acordeón" + Catmull-Rom centrípeto + PCHIP
#              vertical + marcos sin torsión + peralte multi-velocidad + vallas)
#              adaptado a la escala sandbox de RSD con cota de seguridad >= 0.05m.
#==============================================================================
class_name RoadV3Builder
extends RefCounted

const RoadMeshBuilderScript = preload("res://map_editor/road_mesh_builder.gd")
const InertialRoadGeneratorScript = preload("res://map_editor/inertial_road_generator.gd")

const G := 9.81
const CURB_W := 0.5
const SAFETY_Y := 0.04
const ROAD_Y := 0.19          ## altura de la superficie del asfalto en el modo escalones (igual que el perfil fijo)

## Claves de cfg que se copian al estado (cualquiera que no pases usa su valor por defecto).
const CFG_INTS := ["tier_substeps"]
const CFG_FLOATS := ["grade_limit", "tier_cap_small_deg", "cap_radius_lo", "cap_radius_hi", "plan_min_radius", "plan_step", "ds", "road_half_width", "shoulder_width", "design_speed_kmh", "friction_mu", "bank_factor",
	"bank_max_deg", "roll_rate_deg_s", "max_grade", "smooth_curv_m", "smooth_bank_m",
	"banked_radius_m", "banked_total_width", "banked_blend_m", "friction_design",
	"tier_max_bank_deg", "outer_margin", "inner_min_radius", "rail_radius_threshold"]
const CFG_BOOLS := ["enforce_grade", "use_fillet_plan", "banked_enabled", "accordion_enabled", "collapse_saturated"]

class V3State extends RefCounted:
	var closed := false
	var ds := 2.0
	var road_half_width := 4.0
	var shoulder_width := 1.0
	var design_speed_kmh := 130.0
	var friction_mu := 1.25
	var bank_factor := 0.60
	var bank_max_deg := 10.0
	var roll_rate_deg_s := 8.0
	var max_grade := 0.18
	## Pendiente que se IMPONE al perfil vertical (no solo se valida). Sin esto, nodos con mucha
	## diferencia de altura y poca distancia daban carreteras y puentes 100 % verticales.
	var enforce_grade := true
	var grade_limit := 0.14
	var smooth_curv_m := 24.0
	var smooth_bank_m := 36.0
	var banked_enabled := false
	var banked_radius_m := 65.0
	var banked_total_width := 8.0
	var banked_blend_m := 24.0
	var friction_design := 0.75     # friccion con la que se cuenta: el peralte solo cubre lo que la friccion NO da
	var tier_max_bank_deg := 32.0   # peralte maximo (curvas amplias y rapidas)
	var tier_cap_small_deg := 8.0   # peralte maximo en curvas cerradas (zonas lentas)
	var cap_radius_lo := 30.0       # radio (m) donde el tope vale tier_cap_small_deg
	var cap_radius_hi := 120.0      # radio (m) donde el tope llega a tier_max_bank_deg
	var tier_substeps := 3          # sub-escalones por escalon: la subida nunca es un muro
	var tier_speeds_kmh: Array[float] = [40.0, 85.0, 140.0]
	var accordion_enabled := false
	var outer_margin := 1.15
	var collapse_saturated := true
	var inner_min_radius := 4.0
	var rail_radius_threshold := 75.0

	var dense_p := PackedVector2Array()
	var dense_s := PackedFloat64Array()
	var node_s := PackedFloat64Array()
	var smp_s := PackedFloat64Array()
	var smp_p := PackedVector2Array()
	var smp_y := PackedFloat64Array()
	var smp_kappa := PackedFloat64Array()
	var smp_bank := PackedFloat64Array()
	var smp_grade := PackedFloat64Array()
	var smp_flags := PackedInt32Array()
	var smp_w := PackedFloat64Array()
	var smp_tier_bank := PackedFloat64Array()
	var smp_tier_w := PackedFloat64Array()
	var smp_sat := PackedInt32Array()
	var tier_v := PackedFloat64Array()
	var smp_f := PackedVector3Array()
	var smp_r := PackedVector3Array()
	var smp_u := PackedVector3Array()
	var total_length := 0.0
	var min_radius := INF
	var max_grade_found := 0.0
	var bad_samples := 0
	var use_tiers := false
	## Trazado en planta: true = usa el MISMO trazado con arcos (R >= plan_min_radius) que la
	## previsualizacion amarilla, en vez de forzar la spline por cada nodo (que crea "callejones").
	var use_fillet_plan := true
	var plan_min_radius := 25.0
	var plan_step := 3.0
	var h_xs := PackedFloat64Array()      # distancias de los puntos de altura (waypoints proyectados)
	var h_ys := PackedFloat64Array()

static func build_v3_road_node(waypoints: Array[Vector3], closed: bool = false, cfg: Dictionary = {}) -> Dictionary:
	var st := V3State.new()
	st.closed = closed
	st.road_half_width = 3.0
	for key in CFG_FLOATS:
		if cfg.has(key):
			st.set(key, float(cfg[key]))
	for key in CFG_BOOLS:
		if cfg.has(key):
			st.set(key, bool(cfg[key]))
	for key in CFG_INTS:
		if cfg.has(key):
			st.set(key, int(cfg[key]))
	if cfg.has("tier_speeds_kmh"):
		var speeds: Array[float] = []
		for v in cfg["tier_speeds_kmh"]:
			speeds.append(float(v))
		st.tier_speeds_kmh = speeds
	if waypoints.size() < 2:
		return { "node": Node3D.new(), "curve": Curve3D.new(), "total_length": 0.0, "min_radius": INF, "bad_samples": 0 }

	var plan_ok := false
	if st.use_fillet_plan and waypoints.size() >= 3:
		var refined := InertialRoadGeneratorScript.decompose_hairpins(waypoints, st.plan_min_radius, closed)
		plan_ok = _build_plan_from_fillet(st, refined)
	if not plan_ok:
		st.dense_p.clear(); st.dense_s.clear(); st.node_s.clear(); st.h_xs.clear(); st.h_ys.clear()
		_build_plan_table(st, waypoints)
	_resample(st)
	_compute_heights(st, waypoints)
	_limit_grade(st)
	_compute_curvature_and_bank(st)
	_compute_tiers(st)
	_compute_frames(st)
	_validate(st)
	st.use_tiers = st.banked_enabled and _has_banked(st)

	var container := Node3D.new()
	container.name = "RoadV3Network"
	_build_road_mesh(st, container, cfg)
	if cfg.get("build_rails", true):
		_build_rails(st, container)

	# Curva COMPLETA: una muestra cada ~ds (2 m). Antes se decimaba a ~48 puntos para
	# cualquier longitud y puentes/tuneles/rampas heredaban un poligono grosero.
	var curve := Curve3D.new()
	for k in range(st.smp_s.size()):
		curve.add_point(_pos(st, k))
	if closed and st.smp_s.size() > 1:
		curve.add_point(_pos(st, 0))                 # cierra el lazo

	return {
		"node": container,
		"curve": curve,
		"total_length": st.total_length,
		"min_radius": st.min_radius,
		"max_grade": st.max_grade_found,
		"bad_samples": st.bad_samples,
	}

static func _pt(pts: PackedVector2Array, i: int, closed: bool) -> Vector2:
	var n := pts.size()
	if closed: return pts[posmod(i, n)]
	if i < 0: return pts[0] * 2.0 - pts[1]
	if i >= n: return pts[n - 1] * 2.0 - pts[n - 2]
	return pts[i]

static func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, u: float) -> Vector2:
	var t0 := 0.0
	var t1 := t0 + maxf(sqrt(p0.distance_to(p1)), 1e-4)
	var t2 := t1 + maxf(sqrt(p1.distance_to(p2)), 1e-4)
	var t3 := t2 + maxf(sqrt(p2.distance_to(p3)), 1e-4)
	var t := lerpf(t1, t2, u)
	var a1 := p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
	var a2 := p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
	var a3 := p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
	var b1 := a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
	var b2 := a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
	return b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1))

static func _build_plan_table(st: V3State, waypoints: Array[Vector3]) -> void:
	var pts := PackedVector2Array()
	for p in waypoints: pts.append(Vector2(p.x, p.z))
	var n := pts.size()
	var seg_count := n if st.closed else n - 1
	var s := 0.0
	const SUBDIV := 32
	for i in seg_count:
		st.node_s.append(s)
		for j in SUBDIV:
			var q := _catmull_rom(_pt(pts, i - 1, st.closed), _pt(pts, i, st.closed), _pt(pts, i + 1, st.closed), _pt(pts, i + 2, st.closed), float(j) / float(SUBDIV))
			if st.dense_p.size() > 0:
				s += st.dense_p[st.dense_p.size() - 1].distance_to(q)
			st.dense_p.append(q); st.dense_s.append(s)
	var last := _pt(pts, seg_count, st.closed)
	s += st.dense_p[st.dense_p.size() - 1].distance_to(last)
	st.dense_p.append(last); st.dense_s.append(s); st.node_s.append(s)
	st.total_length = s

## Planta a partir del trazado con arcos del generador inercial (el de la previsualizacion):
## rectas + arcos circulares con R >= plan_min_radius, y las horquillas >120 grados se
## descomponen. Asi no hay giros imposibles ni "callejones". Devuelve false si falla.
static func _build_plan_from_fillet(st: V3State, refined: Array[Vector3]) -> bool:
	var ring: Array[Vector3] = refined.duplicate()
	if st.closed and ring.size() >= 3:
		# El generador inercial empieza EN un vertice (esquina viva). Se empieza a mitad
		# del primer tramo recto: ahi no hay curva y el lazo cierra sin pico.
		var rot: Array[Vector3] = [(ring[0] + ring[1]) * 0.5]
		for i in range(1, ring.size()):
			rot.append(ring[i])
		rot.append(ring[0])
		ring = rot

	var pts := InertialRoadGeneratorScript.generate_filleted_path(ring, st.closed, Vector3.ZERO, st.plan_min_radius, 0.82, st.plan_step)
	if pts.size() < 3:
		return false
	var s := 0.0
	for i in pts.size():
		var q := Vector2(pts[i].position.x, pts[i].position.z)
		if i > 0:
			var d: float = st.dense_p[st.dense_p.size() - 1].distance_to(q)
			if d < 0.01:
				continue
			s += d
		st.dense_p.append(q); st.dense_s.append(s)
	if st.dense_p.size() < 3 or s < 1.0:
		return false
	st.total_length = s
	st.node_s = PackedFloat64Array([0.0, s])

	# Alturas: cada waypoint se proyecta sobre el trazado (buscando siempre hacia adelante)
	var start := 0
	var prev_s := -1.0
	for wi in ring.size():
		var w3 := ring[wi]
		var w2 := Vector2(w3.x, w3.z)
		var gap := 60.0
		if wi > 0:
			gap = Vector2(ring[wi - 1].x, ring[wi - 1].z).distance_to(w2)
		var reach: float = st.dense_s[start] + gap * 1.6 + 40.0
		var best := start
		var best_d := INF
		var i := start
		while i < st.dense_p.size() and st.dense_s[i] <= reach:
			var d2 := st.dense_p[i].distance_squared_to(w2)
			if d2 < best_d:
				best_d = d2
				best = i
			i += 1
		var sv: float = st.dense_s[best]
		if wi == 0:
			sv = 0.0
		if sv <= prev_s + 0.01:
			sv = prev_s + 0.01
		st.h_xs.append(sv); st.h_ys.append(w3.y)
		prev_s = sv
		start = best
	if st.closed:
		st.h_xs.append(maxf(st.total_length, prev_s + 0.01)); st.h_ys.append(ring[0].y)
	else:
		st.h_xs[st.h_xs.size() - 1] = maxf(st.total_length, st.h_xs[st.h_xs.size() - 2] + 0.01)
	return st.h_xs.size() >= 2

static func _plan_at(st: V3State, s: float) -> Vector2:
	var i := st.dense_s.bsearch(s)
	if i <= 0: return st.dense_p[0]
	if i >= st.dense_s.size(): return st.dense_p[st.dense_p.size() - 1]
	var denom := maxf(st.dense_s[i] - st.dense_s[i - 1], 1e-6)
	return st.dense_p[i - 1].lerp(st.dense_p[i], (s - st.dense_s[i - 1]) / denom)

static func _resample(st: V3State) -> void:
	var seg_count := st.node_s.size() - 1
	for i in seg_count:
		var s0 := st.node_s[i]; var s1 := st.node_s[i + 1]
		var steps := maxi(1, ceili((s1 - s0) / st.ds))
		for k in steps:
			var s := s0 + (s1 - s0) * float(k) / float(steps)
			st.smp_s.append(s); st.smp_p.append(_plan_at(st, s))
	if not st.closed:
		st.smp_s.append(st.node_s[seg_count]); st.smp_p.append(_plan_at(st, st.node_s[seg_count]))

static func _idx(st: V3State, k: int) -> int:
	var n := st.smp_s.size()
	return posmod(k, n) if st.closed else clampi(k, 0, n - 1)

static func _pos(st: V3State, k: int) -> Vector3:
	return Vector3(st.smp_p[k].x, st.smp_y[k] + SAFETY_Y, st.smp_p[k].y)

## Impone |dy/ds| <= grade_limit al perfil vertical con la mejor aproximacion posible
## a las alturas de los nodos (norma del maximo): se calculan las dos envolventes
## Lipschitz, A = min_j(y_j + g*d) y B = max_j(y_j - g*d), y se toma su media. Si el perfil
## ya cumple, A = B = y y no cambia nada. Si no, el cambio de altura se REPARTE en una rampa
## centrada en el salto (a g = 14 %, 10 m de desnivel ocupan ~71 m a cada lado del nodo).
static func _limit_grade(st: V3State) -> void:
	var n := st.smp_s.size()
	if not st.enforce_grade or n < 3:
		return
	var g := maxf(st.grade_limit, 0.01)
	var lo := st.smp_y.duplicate()
	var hi := st.smp_y.duplicate()
	var laps := 2 if st.closed else 1
	var total := n * laps
	for j in range(1, total):
		var k := _idx(st, j)
		var p := _idx(st, j - 1)
		var step := g * st.smp_p[p].distance_to(st.smp_p[k])
		lo[k] = minf(lo[k], lo[p] + step)
		hi[k] = maxf(hi[k], hi[p] - step)
	for j in range(total - 2, -1, -1):
		var k := _idx(st, j)
		var nx := _idx(st, j + 1)
		var step := g * st.smp_p[k].distance_to(st.smp_p[nx])
		lo[k] = minf(lo[k], lo[nx] + step)
		hi[k] = maxf(hi[k], hi[nx] - step)
	for k in n:
		st.smp_y[k] = (lo[k] + hi[k]) * 0.5


static func _compute_heights(st: V3State, waypoints: Array[Vector3]) -> void:
	var xs := st.node_s
	var ys := PackedFloat64Array()
	if not st.h_xs.is_empty():
		xs = st.h_xs
		ys = st.h_ys
	else:
		for i in xs.size(): ys.append(waypoints[i % waypoints.size()].y)
	var m := xs.size(); var seg := m - 1
	var h := PackedFloat64Array(); var d := PackedFloat64Array()
	for i in seg:
		var hi := maxf(xs[i + 1] - xs[i], 1e-5)
		h.append(hi); d.append((ys[i + 1] - ys[i]) / hi)
	var ts := PackedFloat64Array(); ts.resize(m)
	for i in range(1, seg):
		if d[i - 1] * d[i] <= 0.0: ts[i] = 0.0
		else: ts[i] = (2.0 * h[i] + h[i - 1] + h[i] + 2.0 * h[i - 1]) / ((2.0 * h[i] + h[i - 1]) / d[i - 1] + (h[i] + 2.0 * h[i - 1]) / d[i])
	ts[0] = d[0] if seg > 0 else 0.0
	ts[seg] = d[seg - 1] if seg > 0 else 0.0
	for s in st.smp_s:
		var i := clampi(xs.bsearch(s) - 1, 0, maxi(0, seg - 1))
		var hi := maxf(xs[i + 1] - xs[i], 1e-5)
		var u := clampf((s - xs[i]) / hi, 0.0, 1.0)
		var u2 := u * u; var u3 := u2 * u
		st.smp_y.append((2.0*u3 - 3.0*u2 + 1.0)*ys[i] + (u3 - 2.0*u2 + u)*hi*ts[i] + (-2.0*u3 + 3.0*u2)*ys[i + 1] + (u3 - u2)*hi*ts[i + 1])

static func _smooth(st: V3State, a: PackedFloat64Array, window_m: float) -> PackedFloat64Array:
	var n := a.size()
	var rad := int(window_m / (2.0 * st.ds))
	if rad <= 0: return a
	var out := PackedFloat64Array(); out.resize(n)
	for k in n:
		var sum := 0.0; var wsum := 0.0
		for j in range(-rad, rad + 1):
			if not st.closed and (k + j < 0 or k + j >= n): continue
			var w := 1.0 - absf(float(j)) / float(rad + 1)
			sum += a[_idx(st, k + j)] * w; wsum += w
		out[k] = sum / maxf(wsum, 1e-6)
	return out

static func _compute_curvature_and_bank(st: V3State) -> void:
	var n := st.smp_s.size(); var v := st.design_speed_kmh / 3.6
	var psi := PackedFloat64Array(); psi.resize(n)
	for k in n:
		var t := st.smp_p[_idx(st, k + 1)] - st.smp_p[_idx(st, k - 1)]
		psi[k] = atan2(t.x, t.y)
	var kappa := PackedFloat64Array(); kappa.resize(n)
	for k in n:
		var ia := _idx(st, k - 1); var ib := _idx(st, k + 1)
		var dist := st.smp_p[ia].distance_to(st.smp_p[k]) + st.smp_p[k].distance_to(st.smp_p[ib])
		kappa[k] = angle_difference(psi[ia], psi[ib]) / maxf(dist, 1e-6)
	st.smp_kappa = _smooth(st, kappa, st.smooth_curv_m)

	var bmax := deg_to_rad(st.bank_max_deg)
	var bank := PackedFloat64Array(); bank.resize(n)
	for k in n:
		bank[k] = clampf(-st.bank_factor * atan(v * v * st.smp_kappa[k] / G), -bmax, bmax)
	st.smp_bank = _smooth(st, bank, st.smooth_bank_m)

	st.smp_w.resize(n)
	var raw_w := PackedFloat64Array(); raw_w.resize(n)
	var min_need := deg_to_rad(4.0)
	for k in n:
		var ak := absf(st.smp_kappa[k])
		var sharp := st.banked_enabled and ak > 1.0 / maxf(st.banked_radius_m, 1.0)
		var need := not st.accordion_enabled or (atan(v * v * ak / G) - atan(st.friction_design) >= min_need and _bank_cap(st, 1.0 / maxf(ak, 1e-6)) >= min_need)
		raw_w[k] = 1.0 if (sharp and need) else 0.0
	var max_dw := st.ds / maxf(st.banked_blend_m, 1.0)
	var laps := 2 if st.closed else 1
	for j in range(1, n * laps):
		var k := _idx(st, j); var p := _idx(st, j - 1)
		raw_w[k] = clampf(raw_w[k], raw_w[p] - max_dw, raw_w[p] + max_dw)
	for j in range(n * laps - 2, -1, -1):
		var k := _idx(st, j); var nx := _idx(st, j + 1)
		raw_w[k] = clampf(raw_w[k], raw_w[nx] - max_dw, raw_w[nx] + max_dw)
	for k in n:
		st.smp_w[k] = smoothstep(0.0, 1.0, clampf(raw_w[k], 0.0, 1.0))

static func _has_banked(st: V3State) -> bool:
	for w in st.smp_w:
		if w > 0.05:
			return true
	return false

## ACORDEON INTERIOR (geometrico): el borde interior nunca cruza el centro de curvatura.
## Primero se comprime el arcen interior; si no basta, todo el conjunto se desplaza hacia
## el exterior. Devuelve (arcen interior, arcen exterior, desplazamiento hacia el exterior).
static func _stack_layout(st: V3State, radius: float, total: float, w: float) -> Vector3:
	var sw := lerpf(st.shoulder_width, minf(st.shoulder_width, 0.5), w)
	var sw_in := sw
	var shift := 0.0
	if st.accordion_enabled:
		var limit := maxf(radius - st.inner_min_radius, 0.0)
		sw_in = clampf(limit - total * 0.5 - CURB_W, 0.3, sw)
		shift = maxf(total * 0.5 + CURB_W + sw_in - limit, 0.0)
	return Vector3(sw_in, sw, shift)

## Peralte maximo permitido segun el radio: curvas cerradas (zonas lentas) casi planas,
## curvas amplias y rapidas hasta tier_max_bank_deg.
static func _bank_cap(st: V3State, radius: float) -> float:
	var t := smoothstep(st.cap_radius_lo, st.cap_radius_hi, radius)
	return deg_to_rad(lerpf(st.tier_cap_small_deg, st.tier_max_bank_deg, t))

static func _compute_tiers(st: V3State) -> void:
	st.tier_v.clear()
	var tmp: Array = []
	for kmh in st.tier_speeds_kmh:
		tmp.append(kmh / 3.6)
	tmp.sort()
	var cap_v := st.design_speed_kmh / 3.6 * st.outer_margin
	for v in tmp:
		if st.tier_v.is_empty() or not st.accordion_enabled or v <= cap_v:
			st.tier_v.append(v)
	if st.tier_v.is_empty(): st.tier_v.append(40.0 / 3.6)

	var b := st.tier_v.size(); var n := st.smp_s.size()
	var sub := maxi(1, st.tier_substeps)
	var nb := b * sub                        # tiras de calzada por fila
	st.smp_tier_bank.resize(n * nb); st.smp_tier_w.resize(n * nb); st.smp_sat.resize(n)
	var th_arr := PackedFloat64Array(); th_arr.resize(b)
	var phi := PackedFloat64Array(); phi.resize(b)
	for k in n:
		var w := st.smp_w[k]; var kk := st.smp_kappa[k]
		var sg := 1.0 if kk >= 0.0 else -1.0
		var radius := minf(1.0 / maxf(absf(kk), 1e-6), 1.0e6)
		var total := lerpf(2.0 * st.road_half_width, st.banked_total_width, w)
		var lay := _stack_layout(st, radius, total, w)
		var cap := _bank_cap(st, radius)
		for ti in b:
			var j := ti if sg > 0.0 else b - 1 - ti
			var x_mid := -total * 0.5 + (float(j) + 0.5) * total / float(b)
			var r_lane := maxf(radius + sg * x_mid + lay.z, 10.0)
			th_arr[ti] = atan(st.tier_v[ti] * st.tier_v[ti] / (G * r_lane)) - atan(st.friction_design)
		var wsum := 0.0
		for ti in b:
			var p := 1.0
			if st.accordion_enabled and w > 0.05:
				if st.collapse_saturated:
					# la velocidad de ese escalon no es sostenible en esta curva: se pliega
					p *= 1.0 - smoothstep(0.0, deg_to_rad(6.0), th_arr[ti] - cap)
				if ti < b - 1:
					var fa := 1.0 - smoothstep(deg_to_rad(0.5), deg_to_rad(2.0), th_arr[ti])
					var fb := 1.0 - smoothstep(deg_to_rad(0.5), deg_to_rad(2.0), th_arr[ti + 1])
					p *= 1.0 - fa * fb
			phi[ti] = p; wsum += p
		if wsum < 0.05:
			phi[0] = 1.0; wsum = 1.0
		# RAMPA: desde el borde interior (plano) cada escalon sube hacia su angulo en `sub`
		# pasos, y el angulo nunca baja hacia afuera => no hay muros de un solo tramo.
		var prev := 0.0
		var mask := 0
		for ti in b:
			var target := clampf(th_arr[ti], 0.0, cap)
			if phi[ti] / wsum < 0.02:
				target = prev                            # escalon plegado: continua plano
			target = maxf(target, prev)
			for m in sub:
				var si := ti * sub + m
				st.smp_tier_bank[k * nb + si] = lerpf(prev, target, float(m + 1) / float(sub)) * w
				st.smp_tier_w[k * nb + si] = phi[ti] / wsum / float(sub)
			prev = target
			if th_arr[ti] > cap and w > 0.5 and phi[ti] > 0.5: mask |= (1 << ti)
		st.smp_sat[k] = mask

static func _compute_frames(st: V3State) -> void:
	var n := st.smp_s.size()
	for k in n:
		var f := (_pos(st, _idx(st, k + 1)) - _pos(st, _idx(st, k - 1))).normalized()
		var r := f.cross(Vector3.UP)
		if r.length() < 1e-6: r = Vector3.RIGHT
		r = r.normalized()
		var u := r.cross(f)
		var rot := Basis(f, st.smp_bank[k] * (1.0 - st.smp_w[k]))
		st.smp_f.append(f); st.smp_r.append(rot * r); st.smp_u.append(rot * u)

static func _validate(st: V3State) -> void:
	var n := st.smp_s.size(); var v := st.design_speed_kmh / 3.6
	st.smp_flags.resize(n); st.smp_grade.resize(n)
	for k in n:
		var flags := 0
		var kh := absf(st.smp_kappa[k])
		if kh > 1e-9:
			var r := 1.0 / kh
			st.min_radius = minf(st.min_radius, r)
			# curva con escalones donde ni el peralte maximo permitido sostiene la velocidad de diseno
			if st.smp_w[k] >= 0.5 and atan(v * v * kh / G) - atan(st.friction_design) > _bank_cap(st, r) + deg_to_rad(2.0): flags |= 1
			if st.smp_w[k] < 0.5 and r < (v * v) / (G * (st.friction_mu + tan(absf(st.smp_bank[k]) * (1.0 - st.smp_w[k])))): flags |= 1
		var ia := _idx(st, k - 1); var ib := _idx(st, k + 1)
		var g := (st.smp_y[ib] - st.smp_y[ia]) / maxf(st.smp_p[ia].distance_to(st.smp_p[ib]), 1e-4)
		st.smp_grade[k] = g; st.max_grade_found = maxf(st.max_grade_found, absf(g))
		if absf(g) > st.max_grade: flags |= 2
		if flags != 0: st.bad_samples += 1
		st.smp_flags[k] = flags

static func _profile(st: V3State, k: int) -> PackedVector2Array:
	var nb := st.tier_v.size() * maxi(1, st.tier_substeps)
	var w := st.smp_w[k]
	var left_inner := st.smp_kappa[k] >= 0.0
	var total := lerpf(2.0 * st.road_half_width, st.banked_total_width, w)
	var radius := minf(1.0 / maxf(absf(st.smp_kappa[k]), 1e-6), 1.0e6)
	var lay := _stack_layout(st, radius, total, w)
	var wid := PackedFloat64Array(); wid.resize(nb); var total_eff := 0.0
	for j in nb:
		var ti := j if left_inner else nb - 1 - j
		wid[j] = maxf(total * st.smp_tier_w[k * nb + ti], 0.05)
		total_eff += wid[j]
	var ys := PackedFloat64Array(); ys.resize(nb + 1)
	if left_inner:
		ys[0] = 0.0
		for j in nb: ys[j + 1] = ys[j] + wid[j] * tan(st.smp_tier_bank[k * nb + j])
	else:
		ys[nb] = 0.0
		for j in range(nb - 1, -1, -1): ys[j] = ys[j + 1] + wid[j] * tan(st.smp_tier_bank[k * nb + (nb - 1 - j)])
	var sw_l := lay.x if left_inner else lay.y
	var sw_r := lay.y if left_inner else lay.x
	var x := -total_eff * 0.5 + (lay.z if left_inner else -lay.z)
	var pts := PackedVector2Array()
	pts.append(Vector2(x - CURB_W - sw_l, ys[0] - 0.04))
	pts.append(Vector2(x - CURB_W, ys[0] + 0.06))
	pts.append(Vector2(x, ys[0]))
	for j in nb:
		x += wid[j]; pts.append(Vector2(x, ys[j + 1]))
	pts.append(Vector2(x + CURB_W, ys[nb] + 0.06))
	pts.append(Vector2(x + CURB_W + sw_r, ys[nb] - 0.04))
	return pts

## Punto exterior del perfil (donde va la valla). sd > 0 = lado derecho.
static func _outer_point(st: V3State, k: int, sd: float) -> Vector3:
	var prof := _profile(st, k)
	var q := prof[prof.size() - 1] if sd > 0.0 else prof[0]
	return Vector3(st.smp_p[k].x, st.smp_y[k], st.smp_p[k].y) + st.smp_r[k] * q.x + st.smp_u[k] * (q.y + ROAD_Y)

## Anade el MeshInstance3D y una colision UNICA de triangulos con la misma malla.
static func _add_mesh_and_body(parent: Node3D, mesh: ArrayMesh, material: Material, cfg: Dictionary = {}) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "RoadMeshInstance"
	mi.mesh = mesh
	mi.material_override = material
	parent.add_child(mi)

	var body := StaticBody3D.new()
	body.name = "RoadStaticBody"
	body.add_to_group("road")
	body.set_meta("surface_type", str(cfg.get("surface_type", "asphalt")))
	body.set_meta("friction", float(cfg.get("friction", 1.05)))
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(mesh.get_faces())
	sh.backface_collision = true
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)


static func _build_road_mesh(st: V3State, parent: Node3D, cfg: Dictionary = {}) -> void:
	# Modo escalones: el perfil sale de _profile() (peralte por velocidad + acordeon)
	if st.use_tiers:
		_build_tier_mesh(st, parent, cfg)
		return

	var n := st.smp_s.size()
	var profile: Array[Dictionary] = RoadMeshBuilderScript.get_cross_section_profile(cfg)
	var num_prof := profile.size()
	var uv_scale_v: float = cfg.get("uv_scale_v", RoadMeshBuilderScript.DEFAULT_UV_SCALE_V)

	var rings: Array = []
	for k in n:
		var c := Vector3(st.smp_p[k].x, st.smp_y[k], st.smp_p[k].y)
		var ring: Array[Vector3] = []
		for p_info: Dictionary in profile:
			ring.append(c + st.smp_r[k] * float(p_info["x"]) + st.smp_u[k] * float(p_info["y"]))
		rings.append(ring)

	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := n if st.closed else n - 1
	for k in segs:
		var k1 := _idx(st, k + 1)
		var va := st.smp_s[k] * uv_scale_v
		var vb := (st.total_length if (st.closed and k == n - 1) else st.smp_s[k1]) * uv_scale_v
		var pa: Array[Vector3] = rings[k]
		var pb: Array[Vector3] = rings[k1]
		for p in range(num_prof - 1):
			var ua: float = profile[p]["u"]
			var ub: float = profile[p + 1]["u"]
			# CORRECCION: aqui el marco es (r = adelante x arriba), o sea r apunta a la DERECHA
			# real (+X cuando avanzas hacia -Z). Con esa derecha, el sentido horario (cara
			# frontal en Godot) es a -> c -> d y a -> d -> b. Antes estaba a -> b -> d, que
			# queda al reves y la cara de arriba se descartaba (por eso solo se veian los bordes).
			surf.set_uv(Vector2(ua, va)); surf.add_vertex(pa[p])
			surf.set_uv(Vector2(ua, vb)); surf.add_vertex(pb[p])
			surf.set_uv(Vector2(ub, vb)); surf.add_vertex(pb[p + 1])
			surf.set_uv(Vector2(ua, va)); surf.add_vertex(pa[p])
			surf.set_uv(Vector2(ub, vb)); surf.add_vertex(pb[p + 1])
			surf.set_uv(Vector2(ub, va)); surf.add_vertex(pa[p + 1])

	surf.generate_normals()
	surf.generate_tangents()
	_add_mesh_and_body(parent, surf.commit(), RoadMeshBuilderScript.get_material_for_config(cfg), cfg)


## Colores por tira: 0 arcen | 1 bordillo | 2..nb+1 calzada | nb+2 bordillo | nb+3 arcen
## (nb = escalones x sub-escalones). Mas oscuro = mas inclinado / mas rapido.
static func _strip_color(s: int, nb: int, sub: int, flags: int, sat_mask: int, left_inner: bool, is_dirt: bool = false) -> Color:
	if s >= 2 and s <= nb + 1:
		var j := s - 2
		var ti_sub := j if left_inner else nb - 1 - j      # 0 = interior (lento)
		var ti := floori(float(ti_sub) / float(sub))        # escalon al que pertenece
		if sat_mask & (1 << ti):
			return Color(0.65, 0.30, 0.80)                 # morado: esa velocidad no se sostiene aqui
		if flags & 1: return Color(0.90, 0.15, 0.15)
		if flags & 2: return Color(0.95, 0.55, 0.10)
		var t_sub := float(ti_sub) / maxf(float(nb - 1), 1.0)
		if is_dirt:
			return Color(0.50, 0.37, 0.24).lerp(Color(0.36, 0.26, 0.17), t_sub)
		return Color(0.46, 0.46, 0.49).lerp(Color(0.18, 0.18, 0.21), t_sub)
	if s == 1 or s == nb + 2:
		return Color(0.38, 0.28, 0.19) if is_dirt else Color(0.88, 0.88, 0.90)
	return Color(0.35, 0.32, 0.28)


## Malla del modo escalones: nb + 4 tiras por fila, mismo marco (r, u) en todas las filas.
static func _build_tier_mesh(st: V3State, parent: Node3D, cfg: Dictionary = {}) -> void:
	var is_dirt: bool = str(cfg.get("surface_type", "asphalt")) == "dirt"
	var n := st.smp_s.size()
	var sub := maxi(1, st.tier_substeps)
	var nb := st.tier_v.size() * sub
	var strips := nb + 4
	var per_row := strips * 2
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for k in n:
		var c := Vector3(st.smp_p[k].x, st.smp_y[k], st.smp_p[k].y)
		var prof := _profile(st, k)
		var left_inner := st.smp_kappa[k] >= 0.0
		for s in strips:
			var d := prof[s + 1] - prof[s]
			var n2 := Vector2(-d.y, d.x).normalized()
			var nrm := st.smp_r[k] * n2.x + st.smp_u[k] * n2.y
			var col := _strip_color(s, nb, sub, st.smp_flags[k], st.smp_sat[k], left_inner, is_dirt)
			for side in 2:
				var q := prof[s + side]
				verts.append(c + st.smp_r[k] * q.x + st.smp_u[k] * (q.y + ROAD_Y))
				norms.append(nrm)
				cols.append(col)
	var rows := n if st.closed else n - 1
	for k in rows:
		var k1 := _idx(st, k + 1)
		for s in strips:
			var a := k * per_row + s * 2          # fila k, izquierda
			var bb := a + 1                       # fila k, derecha
			var c2 := k1 * per_row + s * 2        # fila k+1, izquierda
			var d2 := c2 + 1                      # fila k+1, derecha
			idx.append_array(PackedInt32Array([a, c2, d2, a, d2, bb]))   # horario = cara frontal

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	_add_mesh_and_body(parent, mesh, mat, cfg)


static func _build_rails(st: V3State, parent: Node3D) -> void:
	var n := st.smp_s.size()
	var faces := PackedVector3Array()
	var rail_offset: float = st.road_half_width + 1.25
	for k in (n if st.closed else n - 1):
		if absf(st.smp_kappa[k]) < 1.0 / st.rail_radius_threshold: continue
		var sd := 1.0 if st.smp_kappa[k] > 0.0 else -1.0
		var k1 := _idx(st, k + 1)
		var p0: Vector3
		var p1: Vector3
		if st.use_tiers:
			p0 = _outer_point(st, k, sd)
			p1 = _outer_point(st, k1, sd)
		else:
			p0 = _pos(st, k) + st.smp_r[k] * (sd * rail_offset) + st.smp_u[k] * 0.28
			p1 = _pos(st, k1) + st.smp_r[k1] * (sd * rail_offset) + st.smp_u[k1] * 0.28
		var up := Vector3.UP * 0.9
		faces.append_array(PackedVector3Array([p0, p1, p1 + up, p0, p1 + up, p0 + up]))
	if faces.is_empty(): return
	var st_tool := SurfaceTool.new(); st_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in faces: st_tool.add_vertex(v)
	st_tool.generate_normals()
	var mi := MeshInstance3D.new(); mi.name = "RoadGuardrails"; mi.mesh = st_tool.commit()
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.75, 0.78, 0.82); mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat; parent.add_child(mi)
	var body := StaticBody3D.new(); body.name = "RoadGuardrailBody"; body.add_to_group("road")
	var cs := CollisionShape3D.new(); var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces); sh.backface_collision = true; cs.shape = sh
	body.add_child(cs); parent.add_child(body)
