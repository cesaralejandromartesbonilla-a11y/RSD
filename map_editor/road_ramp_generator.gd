#==============================================================================
# Archivo: res://map_editor/road_ramp_generator.gd
# Descripción: Generador de rampas y subidas viales:
#              - Directa (puentes automáticos)
#              - Terraplén (relleno trapezoidal sólido hasta el terreno)
#              - Serpentina Vial (switchbacks zig-zag para pendientes <= 14%)
#==============================================================================
class_name RoadRampGenerator
extends RefCounted

const RoadTerrainSamplerScript = preload("res://map_editor/road_terrain_sampler.gd")

## Talud del terraplen: metros horizontales por cada metro de altura.
const FILL_SLOPE_RUN_PER_RISE: float = 1.15
## El pie del talud se hunde un poco bajo el terreno para que no quede una rendija.
const FILL_TOE_SINK_M: float = 0.35

enum RampMode { DIRECT = 0, EMBANKMENT = 1, SWITCHBACK = 2 }

const RAMP_MODE_LABELS: Array[String] = [
	"📐 Subida: Directa",
	"⛰️ Subida: Terraplén",
	"🐍 Subida: Serpentina",
]

static func generate_switchback_waypoints(
	start_pos: Vector3,
	end_pos: Vector3,
	max_grade: float = 0.14,
	lateral_width: float = 30.0
) -> Array[Vector3]:
	var diff_xz := Vector2(end_pos.x - start_pos.x, end_pos.z - start_pos.z)
	var d_xz := diff_xz.length()
	var dy := end_pos.y - start_pos.y
	if absf(dy) < 2.5 or (d_xz > 0.5 and (absf(dy) / d_xz) <= max_grade):
		return [end_pos]

	var req_len := absf(dy) / maxf(max_grade, 0.05)
	var leg_len := maxf(lateral_width * 1.25, 24.0)
	var legs := clampi(int(ceil(req_len / leg_len)), 2, 7)

	var fwd := (diff_xz.normalized() if d_xz > 0.1 else Vector2(0.0, 1.0))
	var lat := Vector3(-fwd.y, 0.0, fwd.x)

	var out: Array[Vector3] = []
	for i in range(1, legs):
		var t := float(i) / float(legs)
		var base_p := start_pos.lerp(end_pos, t)
		var side := 1.0 if (i % 2 == 1) else -1.0
		out.append(base_p + lat * (side * lateral_width))
	out.append(end_pos)
	return out

## SUBIDA AUTOMATICA. Si entre dos nodos consecutivos el desnivel exige mas pendiente que
## max_grade, la carretera se ALARGA en vez de quedarse corta (antes: un tramo de 300 m de
## horizontal y 300 m de desnivel solo subia lo que permitia el 14 %, y el resto de la subida
## nunca ocurria). Se calcula al reconstruir; los nodos del usuario no se modifican.
##   - rodeo moderado  -> un quiebre lateral ("dog-leg")
##   - rodeo grande    -> espiral (helice) de varias vueltas, con altura uniforme por longitud
static func expand_waypoints_for_grade(
	wps: Array[Vector3],
	closed: bool,
	max_grade: float,
	radius: float
) -> Array[Vector3]:
	var n := wps.size()
	if n < 2:
		return wps.duplicate()
	var out: Array[Vector3] = [wps[0]]
	var pairs := n if closed else n - 1
	for i in pairs:
		var a: Vector3 = wps[i]
		var b: Vector3 = wps[(i + 1) % n]
		out.append_array(_climb_between(a, b, max_grade, radius))
		if not (closed and i == pairs - 1):
			out.append(b)
	return out


## Puntos INTERMEDIOS (sin a ni b) para subir de a a b sin pasar de max_grade.
static func _climb_between(a: Vector3, b: Vector3, max_grade: float, radius: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var d_vec := Vector2(b.x - a.x, b.z - a.z)
	var d := d_vec.length()
	var dy := b.y - a.y
	if absf(dy) < 3.0:
		return out
	var g := maxf(max_grade, 0.03)
	if absf(dy) / maxf(d, 1.0) <= g * 1.03:
		return out                                   # el tramo directo ya cumple
	var g_use := g * 0.92                            # margen: el trazado recorta esquinas
	var need_len := absf(dy) / g_use
	var extra := need_len - d
	var fwd := d_vec / d if d > 0.5 else Vector2(0.0, 1.0)
	var left := Vector2(-fwd.y, fwd.x)

	# 1) rodeo moderado: un quiebre lateral
	var ext := extra * 1.4                           # el filete de la curva acorta el rodeo
	var half := (d + ext) * 0.5
	var w := sqrt(maxf(half * half - d * d * 0.25, 0.0))
	if d > 40.0 and w <= d * 0.6:
		var m := a.lerp(b, 0.5) + Vector3(left.x, 0.0, left.y) * w
		var l1 := Vector2(m.x - a.x, m.z - a.z).length()
		var l2 := Vector2(b.x - m.x, b.z - m.z).length()
		m.y = a.y + dy * l1 / maxf(l1 + l2, 0.001)
		out.append(m)
		return out

	# 2) rodeo grande: espiral. Cada vuelta anade 2*PI*R metros de recorrido.
	var r := maxf(radius, 30.0)
	var loops := clampi(ceili(extra / (TAU * r)), 1, 12)
	var s0 := minf(d * 0.25, r * 1.2)                # recto antes de empezar a girar
	var p0 := Vector2(a.x, a.z) + fwd * s0
	var center := p0 + left * r
	var total_len := d + float(loops) * TAU * r
	var g_eff := dy / total_len                      # pendiente uniforme (<= g_use)
	var steps := loops * 8
	var arc_step := r * PI * 0.25                    # 45 grados por vertice
	var s := s0
	out.append(Vector3(p0.x, a.y + g_eff * s, p0.y))
	for k in range(1, steps + 1):
		var phi := PI * 0.25 * float(k)
		var pos := center + (-left * cos(phi) + fwd * sin(phi)) * r
		s += arc_step
		out.append(Vector3(pos.x, a.y + g_eff * s, pos.y))
	return out


## Terraplen de relleno bajo TODA la carretera elevada (modo "Subida: Terraplen").
## El pie del talud se calcula INTERSECTANDO la recta del talud con el terreno real a cada
## lado (antes se asumia terreno plano bajo el eje: en laderas el talud quedaba flotando de
## un lado y enterrado del otro).
static func attach_embankment_fill(
	road_node: Node3D,
	curve: Curve3D,
	road_half_width: float,
	ground_height_fn: Callable
) -> void:
	if not ground_height_fn.is_valid():
		return
	var top_hw: float = maxf(road_half_width + 0.8, 2.8)
	var smp := RoadTerrainSamplerScript.sample(curve, top_hw, ground_height_fn)
	if smp.pts.size() < 2:
		return
	var raw: Array[Vector2i] = RoadTerrainSamplerScript.find_spans(smp.clear_avg, smp.dists, 0.8, 0.4, 4.0, 8.0)
	var ranges: Array[Vector2i] = []
	for sp in raw:
		ranges.append(Vector2i(maxi(0, sp.x - 1), mini(smp.pts.size() - 1, sp.y + 1)))
	_emit_fill(road_node, smp, ranges, top_hw, ground_height_fn)


## Terraplen SOLO en los tramos que el clasificador marco como FILL (huecos cortos o poco
## profundos). Los huecos profundos o largos los toma el constructor de puentes.
static func build_embankment_spans(
	road_node: Node3D,
	smp,
	segs: Array,
	road_half_width: float,
	ground_height_fn: Callable
) -> void:
	if segs.is_empty() or not ground_height_fn.is_valid():
		return
	var top_hw: float = maxf(road_half_width + 0.8, 2.8)
	var ranges: Array[Vector2i] = []
	for seg in segs:
		ranges.append(Vector2i(seg.i0, seg.i1))
	_emit_fill(road_node, smp, ranges, top_hw, ground_height_fn)


static func _emit_fill(road_node: Node3D, smp, ranges: Array[Vector2i], top_hw: float, ground_fn: Callable) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.42, 0.36, 0.29)
	var any_quad := false
	for rg in ranges:
		var tops_l: Array[Vector3] = []
		var tops_r: Array[Vector3] = []
		var toes_l: Array[Vector3] = []
		var toes_r: Array[Vector3] = []
		for i in range(rg.x, rg.y + 1):
			var p: Vector3 = smp.pts[i]
			var r: Vector3 = smp.rights[i]
			var y_top: float = p.y - 0.05
			var tl: Vector3 = p - r * top_hw
			var tr: Vector3 = p + r * top_hw
			tl.y = y_top
			tr.y = y_top
			tops_l.append(tl)
			tops_r.append(tr)
			toes_l.append(_find_toe(tl, -r, ground_fn))
			toes_r.append(_find_toe(tr, r, ground_fn))
		for k in range(tops_l.size() - 1):
			if tops_l[k].y - toes_l[k].y > 0.15 or tops_l[k + 1].y - toes_l[k + 1].y > 0.15:
				_add_quad(st, tops_l[k], tops_l[k + 1], toes_l[k + 1], toes_l[k], col)
				any_quad = true
			if tops_r[k].y - toes_r[k].y > 0.15 or tops_r[k + 1].y - toes_r[k + 1].y > 0.15:
				_add_quad(st, toes_r[k], toes_r[k + 1], tops_r[k + 1], tops_r[k], col)
				any_quad = true
	if not any_quad:
		return

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "RoadEmbankmentFill"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	road_node.add_child(mi)

	var sb := StaticBody3D.new()
	sb.name = "RoadEmbankmentBody"
	sb.add_to_group("terrain")
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(mesh.get_faces())
	sh.backface_collision = true
	cs.shape = sh
	sb.add_child(cs)
	road_node.add_child(sb)


## Pie del talud: avanza desde el borde `top` en la direccion horizontal `dir` hasta que la
## recta del talud (y = top.y - t / FILL_SLOPE_RUN_PER_RISE) corta el terreno, y afina con
## biseccion. Si el terreno ya esta a la altura del borde devuelve `top` (sin talud).
static func _find_toe(top: Vector3, dir: Vector3, ground_fn: Callable) -> Vector3:
	var g0: float = float(ground_fn.call(top.x, top.z))
	if top.y - g0 <= 0.05:
		return top
	var step: float = clampf((top.y - g0) * 0.35, 0.75, 3.0)
	var t_prev: float = 0.0
	var t: float = 0.0
	for _i in 48:
		t += step
		var q: Vector3 = top + dir * t
		var g: float = float(ground_fn.call(q.x, q.z))
		if top.y - t / FILL_SLOPE_RUN_PER_RISE <= g:
			var lo: float = t_prev
			var hi: float = t
			for _j in 7:
				var mid: float = (lo + hi) * 0.5
				var qm: Vector3 = top + dir * mid
				var gm: float = float(ground_fn.call(qm.x, qm.z))
				if top.y - mid / FILL_SLOPE_RUN_PER_RISE > gm:
					lo = mid
				else:
					hi = mid
			var qh: Vector3 = top + dir * hi
			var gh: float = float(ground_fn.call(qh.x, qh.z))
			return Vector3(qh.x, gh - FILL_TOE_SINK_M, qh.z)
		t_prev = t
	# El talud no corta el terreno en el alcance maximo (zanja muy honda): pendiente base
	var qf: Vector3 = top + dir * t
	return Vector3(qf.x, top.y - t / FILL_SLOPE_RUN_PER_RISE, qf.z)


static func _add_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, col: Color) -> void:
	st.set_color(col); st.add_vertex(v0)
	st.set_color(col); st.add_vertex(v1)
	st.set_color(col); st.add_vertex(v2)
	st.set_color(col); st.add_vertex(v0)
	st.set_color(col); st.add_vertex(v2)
	st.set_color(col); st.add_vertex(v3)
