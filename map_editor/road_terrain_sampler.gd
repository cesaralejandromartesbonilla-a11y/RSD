#==============================================================================
# Archivo: res://map_editor/road_terrain_sampler.gd
# Descripcion: UNICA fuente de muestreo carretera <-> terreno para puentes, tuneles
#              y rampas. Antes cada constructor remuestreaba la curva a 4 m fijos,
#              leia el terreno solo bajo el eje y decidia vanos sin histeresis.
#
#   - Muestreo ADAPTATIVO por giro: en curvas cerradas hay una muestra cada pocos
#     grados (por defecto 3), asi cables, arcos y boveda salen como curvas reales
#     y no como poligonos de 8 lados. En rectas llega a max_step (4 m).
#   - Terreno leido en TRES puntos por muestra (borde izq., eje, borde der.).
#   - Deteccion de tramos con HISTERESIS, fusion de huecos cortos y longitud minima.
#==============================================================================
class_name RoadTerrainSampler
extends RefCounted


class Samples:
	var pts: Array[Vector3] = []
	var rights: Array[Vector3] = []          # lateral horizontal (derecha)
	var dists := PackedFloat32Array()        # distancia a lo largo de la curva
	var ground_c := PackedFloat32Array()     # terreno bajo el eje
	var ground_l := PackedFloat32Array()     # terreno en el borde izquierdo (half_width)
	var ground_r := PackedFloat32Array()     # terreno en el borde derecho
	var clear_avg := PackedFloat32Array()    # altura libre media: y - media ponderada del terreno a lo ancho
	var clear_min := PackedFloat32Array()    # altura libre en el PEOR punto: y - terreno mas alto a lo ancho
	var bury_fan := PackedFloat32Array()     # enterramiento MINIMO en abanico (eje, +-half_width, +-(half_width+fan_extra)):
	                                         # cuanto terreno hay encima de la carretera en TODO el abanico (un cerro, no una zanja)
	var has_terrain := false


## Muestrea la curva. half_width = semiancho en el que se lee el terreno a cada lado.
static func sample(
	curve: Curve3D,
	half_width: float,
	ground_fn: Callable,
	max_step: float = 4.0,
	min_step: float = 0.75,
	max_turn_deg: float = 3.0,
	fan_extra: float = 3.0
) -> Samples:
	var s := Samples.new()
	if curve == null:
		return s
	var total := curve.get_baked_length()
	if total < 0.5:
		return s
	s.has_terrain = ground_fn.is_valid()

	# 1) elegir distancias: una muestra cada max_step o cada max_turn_deg de giro
	var picks := PackedFloat32Array([0.0])
	var prev_d := 0.0
	var prev_h := _heading(curve, 0.0, total)
	var max_turn := deg_to_rad(max_turn_deg)
	var fine := 0.5
	var d := fine
	while d < total - 0.25:
		var h := _heading(curve, d, total)
		var since := d - prev_d
		if since >= max_step or (since >= min_step and absf(angle_difference(prev_h, h)) >= max_turn):
			picks.append(d)
			prev_d = d
			prev_h = h
		d += fine
	if picks.size() > 1 and total - picks[picks.size() - 1] < 0.5:
		picks[picks.size() - 1] = total
	else:
		picks.append(total)

	# 2) datos por muestra + terreno en 3 puntos del ancho
	for dd in picks:
		var p := curve.sample_baked(dd, true)
		var fwd := _tangent_xz(curve, dd, total)
		var right := fwd.cross(Vector3.UP)
		right = right.normalized() if right.length_squared() > 1e-8 else Vector3.RIGHT
		var gc := 0.0
		var gl := 0.0
		var gr := 0.0
		var g_fan_min := 0.0
		if s.has_terrain:
			var pl := p - right * half_width
			var pr := p + right * half_width
			var pl2 := p - right * (half_width + fan_extra)
			var pr2 := p + right * (half_width + fan_extra)
			gc = float(ground_fn.call(p.x, p.z))
			gl = float(ground_fn.call(pl.x, pl.z))
			gr = float(ground_fn.call(pr.x, pr.z))
			var gl2 := float(ground_fn.call(pl2.x, pl2.z))
			var gr2 := float(ground_fn.call(pr2.x, pr2.z))
			g_fan_min = minf(minf(gc, gl), minf(minf(gr, gl2), gr2))
		s.pts.append(p)
		s.rights.append(right)
		s.dists.append(dd)
		s.ground_c.append(gc)
		s.ground_l.append(gl)
		s.ground_r.append(gr)
		s.clear_avg.append(p.y - (gl + 2.0 * gc + gr) * 0.25)
		s.clear_min.append(p.y - maxf(gc, maxf(gl, gr)))
		s.bury_fan.append(g_fan_min - p.y)
	return s


static func _tangent_xz(curve: Curve3D, d: float, total: float) -> Vector3:
	var a := curve.sample_baked(maxf(d - 0.5, 0.0), true)
	var b := curve.sample_baked(minf(d + 0.5, total), true)
	var t := b - a
	t.y = 0.0
	return t.normalized() if t.length_squared() > 1e-8 else Vector3.FORWARD


static func _heading(curve: Curve3D, d: float, total: float) -> float:
	var t := _tangent_xz(curve, d, total)
	return atan2(t.x, t.z)


## Tramos contiguos donde values >= enter. Una vez dentro, se sale solo si values < leave
## (histeresis: el ruido del terreno ya no parte un puente o tunel en pedazos).
## Los huecos menores a merge_gap se fusionan y los tramos menores a min_len se descartan.
static func find_spans(
	values: PackedFloat32Array,
	dists: PackedFloat32Array,
	enter: float,
	leave: float,
	min_len: float = 6.0,
	merge_gap: float = 12.0
) -> Array[Vector2i]:
	var raw: Array[Vector2i] = []
	var in_span := false
	var start := 0
	for i in values.size():
		if not in_span:
			if values[i] >= enter:
				in_span = true
				start = i
		elif values[i] < leave:
			raw.append(Vector2i(start, i - 1))
			in_span = false
	if in_span:
		raw.append(Vector2i(start, values.size() - 1))

	var merged: Array[Vector2i] = []
	for sp in raw:
		if not merged.is_empty() and dists[sp.x] - dists[merged[merged.size() - 1].y] < merge_gap:
			merged[merged.size() - 1] = Vector2i(merged[merged.size() - 1].x, sp.y)
		else:
			merged.append(sp)

	var out: Array[Vector2i] = []
	for sp in merged:
		if dists[sp.y] - dists[sp.x] >= min_len:
			out.append(sp)
	return out


## Indices de muestras separadas al menos `spacing` metros (incluye el primero y el ultimo).
## Para elementos DISCRETOS (pilares, montantes, pendolas): se colocan cada ~N metros
## sin importar cuantas muestras extra haya en las curvas.
static func pick_every(dists: PackedFloat32Array, i0: int, i1: int, spacing: float) -> PackedInt32Array:
	var out := PackedInt32Array([i0])
	var last := dists[i0]
	for i in range(i0 + 1, i1 + 1):
		if dists[i] - last >= spacing:
			out.append(i)
			last = dists[i]
	if out[out.size() - 1] != i1:
		out.append(i1)
	return out


## Indice de la muestra mas cercana a la distancia target_d dentro de [i0, i1].
static func index_at(dists: PackedFloat32Array, i0: int, i1: int, target_d: float) -> int:
	var best := i0
	var best_e := INF
	for i in range(i0, i1 + 1):
		var e := absf(dists[i] - target_d)
		if e < best_e:
			best_e = e
			best = i
	return best
