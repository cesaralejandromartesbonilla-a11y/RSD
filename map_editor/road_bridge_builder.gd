#==============================================================================
# Archivo: res://map_editor/road_bridge_builder.gd
# Descripcion: Generador modular de puentes por longitud de vano:
#              Viga (<36m), Celosia (36-72m), Arco (72-115m) y Colgante (>=115m).
#
# v2 (terreno + curvas):
#   - Muestreo y deteccion de vanos con RoadTerrainSampler (adaptativo por giro,
#     terreno leido a lo ancho, histeresis).
#   - Cables, cordones y nervios del arco son TUBOS barridos sobre la trayectoria
#     densa: en un giro de 90 grados son una curva continua, no 8 segmentos.
#   - Los elementos discretos (pilares, montantes, pendolas) se colocan por
#     DISTANCIA, no por indice de muestra.
#   - Cada pilar lee el terreno REAL bajo su propia posicion.
#   - La distancia a otras carreteras se mide en XZ (antes se mezclaba con la altura
#     y fallaba justo al cruzar por encima de otra carretera).
#==============================================================================
class_name RoadBridgeBuilder
extends RefCounted

const RoadTerrainSamplerScript = preload("res://map_editor/road_terrain_sampler.gd")
const RoadTerrainClassifierScript = preload("res://map_editor/road_terrain_classifier.gd")

enum BridgeType { BEAM = 0, TRUSS = 1, ARCH = 2, SUSPENSION = 3 }

const MIN_CLEARANCE_M: float = 2.0
const DECK_CLEARANCE_M: float = 1.5
const ROAD_AVOID_RADIUS_M: float = 6.5
const CABLE_RADIUS_M: float = 0.14

# Contexto del puente que se esta construyendo (se fija en attach_bridge_supports)
static var _ground_fn: Callable = Callable()
static var _other_xz: Array[PackedVector2Array] = []


## Compatibilidad: muestrea, clasifica y construye SOLO los puentes. Lo normal es llamar a
## RoadStructures.attach_all, que clasifica una vez y reparte los tramos entre constructores.
static func attach_bridge_supports(
	road_node: Node3D,
	curve: Curve3D,
	road_half_width: float,
	ground_height_fn: Callable,
	other_curves: Array[Curve3D] = []
) -> void:
	var smp := RoadTerrainSamplerScript.sample(curve, road_half_width, ground_height_fn)
	if smp.pts.size() < 2:
		return
	var segs := RoadTerrainClassifierScript.classify(smp)
	build_bridge_spans(road_node, smp,
		RoadTerrainClassifierScript.of_kind(segs, RoadTerrainClassifierScript.Kind.BRIDGE),
		road_half_width, ground_height_fn, other_curves)


## Construye los tramos BRIDGE ya clasificados (el tipo viene en seg.bridge_type).
static func build_bridge_spans(
	road_node: Node3D,
	smp,
	segs: Array,
	road_half_width: float,
	ground_height_fn: Callable,
	other_curves: Array[Curve3D] = []
) -> void:
	if segs.is_empty():
		return
	_ground_fn = ground_height_fn
	_other_xz = _flatten_curves(other_curves)
	var pts: Array[Vector3] = smp.pts
	var rights: Array[Vector3] = smp.rights
	var dists: PackedFloat32Array = smp.dists
	var ground_ys: PackedFloat32Array = smp.ground_c
	var clearances: PackedFloat32Array = smp.clear_avg

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_body := StaticBody3D.new()
	col_body.name = "BridgePillarBodies"
	col_body.add_to_group("road")

	var deck_hw: float = maxf(road_half_width * 0.88, 2.2)
	var deck_thick: float = 0.65
	var concrete_col := Color(0.52, 0.54, 0.57)
	var steel_col := Color(0.32, 0.42, 0.52)
	var cable_col := Color(0.72, 0.75, 0.78)

	for seg in segs:
		var i0: int = seg.i0
		var i1: int = seg.i1
		if dists[i1] - dists[i0] < 6.0:
			continue
		# Tablero inferior (una muestra cada pocos grados en curvas)
		for i in range(i0, i1):
			var a0 := pts[i] - rights[i] * deck_hw - Vector3(0.0, 0.05, 0.0)
			var b0 := pts[i] + rights[i] * deck_hw - Vector3(0.0, 0.05, 0.0)
			var c0 := a0 - Vector3(0.0, deck_thick, 0.0)
			var d0 := b0 - Vector3(0.0, deck_thick, 0.0)
			var a1 := pts[i + 1] - rights[i + 1] * deck_hw - Vector3(0.0, 0.05, 0.0)
			var b1 := pts[i + 1] + rights[i + 1] * deck_hw - Vector3(0.0, 0.05, 0.0)
			var c1 := a1 - Vector3(0.0, deck_thick, 0.0)
			var d1 := b1 - Vector3(0.0, deck_thick, 0.0)
			_add_quad(st, c0, c1, d1, d0, concrete_col)
			_add_quad(st, a0, a1, c1, c0, concrete_col)
			_add_quad(st, d0, d1, b1, b0, concrete_col)
		# Estribos: el puente se ANCLA al terreno en ambos extremos
		_add_abutment(st, col_body, pts, rights, i0, i0 + 1, deck_hw, deck_thick, concrete_col)
		_add_abutment(st, col_body, pts, rights, i1, i1 - 1, deck_hw, deck_thick, concrete_col)

		match seg.bridge_type:
			BridgeType.BEAM:
				_build_beam_span(st, col_body, pts, rights, dists, ground_ys, clearances, i0, i1, deck_hw, deck_thick, concrete_col)
			BridgeType.TRUSS:
				_build_truss_span(st, col_body, pts, rights, dists, ground_ys, clearances, i0, i1, road_half_width, deck_thick, steel_col, concrete_col)
			BridgeType.ARCH:
				_build_arch_span(st, pts, rights, dists, ground_ys, i0, i1, deck_hw, deck_thick, steel_col, concrete_col)
			BridgeType.SUSPENSION:
				_build_suspension_span(st, col_body, pts, rights, dists, ground_ys, i0, i1, road_half_width, deck_thick, steel_col, cable_col, concrete_col)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "BridgeSupports"
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # los tubos se ven por ambos lados
	mi.material_override = mat
	road_node.add_child(mi)
	if col_body.get_child_count() > 0:
		road_node.add_child(col_body)
	else:
		col_body.free()


## Estribo de hormigon bajo el extremo del tablero, hundido hasta el terreno REAL.
static func _add_abutment(
	st: SurfaceTool, col_body: StaticBody3D,
	pts: Array[Vector3], rights: Array[Vector3],
	i: int, toward: int, deck_hw: float, deck_thick: float, col: Color
) -> void:
	var fwd := pts[toward] - pts[i]
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	var gy: float = pts[i].y - 3.0
	if _ground_fn.is_valid():
		gy = float(_ground_fn.call(pts[i].x, pts[i].z))
	var top_y: float = pts[i].y - deck_thick * 0.5
	var bot_y: float = minf(gy - 1.0, top_y - 1.0)
	var h: float = top_y - bot_y
	if h < 0.8:
		return
	var center := Vector3(pts[i].x, (top_y + bot_y) * 0.5, pts[i].z)
	var size := Vector3(deck_hw * 2.0 + 0.8, h, 2.2)
	var bas := Basis(rights[i], Vector3.UP, -fwd)
	_add_oriented_box(st, center, bas, size, col)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(bas, center)
	col_body.add_child(cs)


static func classify_bridge_type(span_len: float) -> int:
	if span_len < 36.0:
		return BridgeType.BEAM
	elif span_len < 72.0:
		return BridgeType.TRUSS
	elif span_len < 115.0:
		return BridgeType.ARCH
	return BridgeType.SUSPENSION


# ---------------------------------------------------------------- otras carreteras
## Aplana las otras curvas a polilineas XZ (cada ~3 m) UNA vez por puente.
static func _flatten_curves(curves: Array[Curve3D]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for c in curves:
		if c == null or c.get_baked_length() < 1.0:
			continue
		var poly := PackedVector2Array()
		var total := c.get_baked_length()
		var d := 0.0
		while d < total:
			var p := c.sample_baked(d, true)
			poly.append(Vector2(p.x, p.z))
			d += 3.0
		var pe := c.sample_baked(total, true)
		poly.append(Vector2(pe.x, pe.z))
		out.append(poly)
	return out


## Distancia en XZ: un pilar no puede caer sobre otra carretera aunque pase a otra altura.
static func _is_near_other_road(wx: float, wz: float) -> bool:
	var q := Vector2(wx, wz)
	for poly in _other_xz:
		for i in range(poly.size() - 1):
			var cp := Geometry2D.get_closest_point_to_segment(q, poly[i], poly[i + 1])
			if cp.distance_to(q) < ROAD_AVOID_RADIUS_M:
				return true
	return false


# ---------------------------------------------------------------- pilares
static func _add_pier(
	st: SurfaceTool,
	col_body: StaticBody3D,
	px: float,
	pz: float,
	top_y: float,
	ground_y: float,
	width: float,
	col: Color
) -> void:
	if _is_near_other_road(px, pz):
		return
	var gy: float = ground_y
	if _ground_fn.is_valid():
		gy = float(_ground_fn.call(px, pz))      # terreno REAL bajo ESTE pilar
	var bot_y: float = minf(gy - 1.2, top_y - 1.0)
	var h: float = maxf(top_y - bot_y, 1.0)
	var cy: float = (top_y + bot_y) * 0.5
	var center := Vector3(px, cy, pz)
	_add_box(st, center, Vector3(width, h, width), col)
	_add_box(st, Vector3(px, bot_y + 0.6, pz), Vector3(width * 1.45, 1.2, width * 1.45), col)   # zapata
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(width, h, width)
	cs.shape = bs
	cs.position = center
	col_body.add_child(cs)


# ---------------------------------------------------------------- tipos de vano
static func _build_beam_span(
	st: SurfaceTool, col_body: StaticBody3D,
	pts: Array[Vector3], rights: Array[Vector3], dists: PackedFloat32Array,
	ground_ys: PackedFloat32Array, clearances: PackedFloat32Array,
	i0: int, i1: int, deck_hw: float, deck_thick: float, col: Color
) -> void:
	var last_d := dists[i0] - 8.0
	for i in range(i0 + 1, i1):
		if clearances[i] < MIN_CLEARANCE_M:
			continue
		if dists[i] - last_d < 14.0:
			continue
		last_d = dists[i]
		var top_y := pts[i].y - deck_thick * 0.6
		var offsets: Array = [-deck_hw * 0.52, deck_hw * 0.52] if deck_hw >= 3.8 else [0.0]
		for ov in offsets:
			var p_xz := pts[i] + rights[i] * float(ov)
			_add_pier(st, col_body, p_xz.x, p_xz.z, top_y, ground_ys[i], 1.4, col)


static func _build_truss_span(
	st: SurfaceTool, col_body: StaticBody3D,
	pts: Array[Vector3], rights: Array[Vector3], dists: PackedFloat32Array,
	ground_ys: PackedFloat32Array, clearances: PackedFloat32Array,
	i0: int, i1: int, road_hw: float, deck_thick: float,
	steel_col: Color, concrete_col: Color
) -> void:
	var truss_h := 4.8
	var side_x := road_hw + 0.65
	var up := Vector3(0.0, truss_h, 0.0)

	# Cordones superiores CONTINUOS (tubo): siguen la curva sin facetas
	for sd_v in [-1.0, 1.0]:
		var sd: float = float(sd_v)
		var top_path: Array[Vector3] = []
		for i in range(i0, i1 + 1):
			top_path.append(pts[i] + rights[i] * (sd * side_x) + up)
		_add_tube(st, top_path, 0.2, steel_col, 6)

	# Montantes y diagonales por paneles de ~4 m (por distancia)
	var pk := RoadTerrainSamplerScript.pick_every(dists, i0, i1, 4.0)
	for n in range(pk.size()):
		var a := pk[n]
		for sd_v in [-1.0, 1.0]:
			var sd: float = float(sd_v)
			var b0: Vector3 = pts[a] + rights[a] * (sd * side_x)
			var t0: Vector3 = b0 + up
			_add_beam(st, b0, t0, 0.30, steel_col)                       # montante
			if n < pk.size() - 1:
				var c := pk[n + 1]
				var b1: Vector3 = pts[c] + rights[c] * (sd * side_x)
				var t1: Vector3 = b1 + up
				if n % 2 == 0:
					_add_beam(st, b0, t1, 0.25, steel_col)                # diagonal
				else:
					_add_beam(st, t0, b1, 0.25, steel_col)
		if n % 2 == 0:
			_add_beam(st, pts[a] - rights[a] * side_x + up, pts[a] + rights[a] * side_x + up, 0.30, steel_col)   # travesano

	# Pilares intermedios cada ~30 m si la altura no es extrema (<24 m)
	var pp := RoadTerrainSamplerScript.pick_every(dists, i0, i1, 30.0)
	for q in range(1, pp.size() - 1):
		var m := pp[q]
		if clearances[m] >= MIN_CLEARANCE_M and clearances[m] < 24.0:
			_add_pier(st, col_body, pts[m].x, pts[m].z, pts[m].y - deck_thick * 0.6, ground_ys[m], 1.8, concrete_col)


static func _build_arch_span(
	st: SurfaceTool,
	pts: Array[Vector3], rights: Array[Vector3], dists: PackedFloat32Array,
	ground_ys: PackedFloat32Array, i0: int, i1: int,
	deck_hw: float, deck_thick: float, steel_col: Color, concrete_col: Color
) -> void:
	var span_len := maxf(dists[i1] - dists[i0], 1.0)
	var arch_drop := clampf(span_len * 0.22, 6.0, 22.0)
	var rib_off := deck_hw * 0.72
	var arch_ys := PackedFloat32Array()
	var left_path: Array[Vector3] = []
	var right_path: Array[Vector3] = []
	for i in range(i0, i1 + 1):
		var u := (dists[i] - dists[i0]) / span_len
		var parabola := 4.0 * u * (1.0 - u)          # 0 en extremos, 1 en el centro
		var crown_y := pts[i].y - deck_thick - 0.15
		var spring_y := maxf(ground_ys[i] - 0.5, pts[i].y - arch_drop)
		var arch_y := lerpf(spring_y, crown_y, parabola)
		arch_ys.append(arch_y)
		var c := Vector3(pts[i].x, arch_y, pts[i].z)
		left_path.append(c - rights[i] * rib_off)
		right_path.append(c + rights[i] * rib_off)
	# Nervios: tubos continuos sobre la trayectoria densa
	_add_tube(st, left_path, 0.42, steel_col, 8)
	_add_tube(st, right_path, 0.42, steel_col, 8)
	# Columnas de timpano cada ~4 m
	var pk := RoadTerrainSamplerScript.pick_every(dists, i0, i1, 4.0)
	for i in pk:
		var arch_y := arch_ys[i - i0]
		if pts[i].y - arch_y > 1.0:
			var drop := Vector3(0.0, deck_thick * 0.5, 0.0)
			_add_beam(st, left_path[i - i0], pts[i] - rights[i] * rib_off - drop, 0.35, concrete_col)
			_add_beam(st, right_path[i - i0], pts[i] + rights[i] * rib_off - drop, 0.35, concrete_col)


static func _build_suspension_span(
	st: SurfaceTool, col_body: StaticBody3D,
	pts: Array[Vector3], rights: Array[Vector3], dists: PackedFloat32Array,
	ground_ys: PackedFloat32Array, i0: int, i1: int,
	road_hw: float, deck_thick: float,
	steel_col: Color, cable_col: Color, concrete_col: Color
) -> void:
	var span_len := maxf(dists[i1] - dists[i0], 1.0)
	# Torres a 22 % y 78 % de la LONGITUD del vano (antes: 22 % y 78 % de las muestras)
	var t1_idx := RoadTerrainSamplerScript.index_at(dists, i0 + 1, i1 - 1, dists[i0] + span_len * 0.22)
	var t2_idx := RoadTerrainSamplerScript.index_at(dists, i0 + 1, i1 - 1, dists[i0] + span_len * 0.78)
	var tower_h := clampf(span_len * 0.13, 12.0, 24.0)
	var cable_x := road_hw + 0.85

	for ti in [t1_idx, t2_idx]:
		var p := pts[ti]
		var r := rights[ti]
		var top_y := p.y + tower_h
		for sd_v in [-1.0, 1.0]:
			var sd: float = float(sd_v)
			var leg_pos: Vector3 = p + r * (sd * cable_x)
			_add_beam(st, leg_pos - Vector3(0.0, deck_thick, 0.0), Vector3(leg_pos.x, top_y, leg_pos.z), 1.1, steel_col)
			_add_pier(st, col_body, leg_pos.x, leg_pos.z, p.y - deck_thick, ground_ys[ti], 1.3, concrete_col)
		_add_beam(st, p - r * cable_x + Vector3(0.0, tower_h * 0.95, 0.0), p + r * cable_x + Vector3(0.0, tower_h * 0.95, 0.0), 0.8, steel_col)
		_add_beam(st, p - r * cable_x + Vector3(0.0, tower_h * 0.55, 0.0), p + r * cable_x + Vector3(0.0, tower_h * 0.55, 0.0), 0.6, steel_col)

	# Altura del cable en cada muestra (parabola entre torres + catenaria a los anclajes)
	var d_t1 := dists[t1_idx]
	var d_t2 := dists[t2_idx]
	var cys := PackedFloat32Array()
	var cable_l: Array[Vector3] = []
	var cable_r: Array[Vector3] = []
	for i in range(i0, i1 + 1):
		var d := dists[i]
		var cy: float
		if d <= d_t1:
			var u := clampf((d - dists[i0]) / maxf(d_t1 - dists[i0], 1.0), 0.0, 1.0)
			cy = lerpf(pts[i0].y + 0.5, pts[t1_idx].y + tower_h, u * u * 0.4 + u * 0.6)
		elif d >= d_t2:
			var u := clampf((dists[i1] - d) / maxf(dists[i1] - d_t2, 1.0), 0.0, 1.0)
			cy = lerpf(pts[i1].y + 0.5, pts[t2_idx].y + tower_h, u * u * 0.4 + u * 0.6)
		else:
			var u := clampf((d - d_t1) / maxf(d_t2 - d_t1, 1.0), 0.0, 1.0)
			var sag := 4.0 * u * (1.0 - u)
			var top_avg := lerpf(pts[t1_idx].y + tower_h, pts[t2_idx].y + tower_h, u)
			cy = lerpf(top_avg, pts[i].y + 1.8, sag)
		cys.append(cy)
		cable_l.append(Vector3(pts[i].x, cy, pts[i].z) - rights[i] * cable_x)
		cable_r.append(Vector3(pts[i].x, cy, pts[i].z) + rights[i] * cable_x)

	# Cables principales: UN tubo continuo por lado (curva real en los giros cerrados)
	_add_tube(st, cable_l, CABLE_RADIUS_M, cable_col, 6)
	_add_tube(st, cable_r, CABLE_RADIUS_M, cable_col, 6)

	# Pendolas verticales cada ~3 m (por distancia)
	if i1 - i0 >= 2:
		for i in RoadTerrainSamplerScript.pick_every(dists, i0 + 1, i1 - 1, 3.0):
			var k := i - i0
			_add_beam(st, cable_l[k], pts[i] - rights[i] * cable_x, 0.12, cable_col)
			_add_beam(st, cable_r[k], pts[i] + rights[i] * cable_x, 0.12, cable_col)


# ---------------------------------------------------------------- geometria
## Tubo barrido sobre `path` con marcos por TRANSPORTE PARALELO (sin torsion).
## Con un path denso (el muestreador pone una muestra cada ~3 grados de giro) el
## resultado es una curva continua. Las normales salen suavizadas (vertices compartidos).
static func _add_tube(st: SurfaceTool, path: Array[Vector3], radius: float, col: Color, sides: int = 6) -> void:
	var n := path.size()
	if n < 2:
		return
	var tans: Array[Vector3] = []
	for i in n:
		var t := path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]
		tans.append(t.normalized() if t.length_squared() > 1e-10 else Vector3.FORWARD)
	var nrm := tans[0].cross(Vector3.UP)
	if nrm.length_squared() < 1e-6:
		nrm = tans[0].cross(Vector3.RIGHT)
	nrm = nrm.normalized()
	var rings: Array[PackedVector3Array] = []
	for i in n:
		if i > 0:
			nrm = nrm - tans[i] * nrm.dot(tans[i])
			if nrm.length_squared() < 1e-8:
				nrm = tans[i].cross(Vector3.UP)
				if nrm.length_squared() < 1e-8:
					nrm = tans[i].cross(Vector3.RIGHT)
			nrm = nrm.normalized()
		var bnrm := tans[i].cross(nrm)
		var ring := PackedVector3Array()
		for s in sides:
			var ang := TAU * float(s) / float(sides)
			ring.append(path[i] + (nrm * cos(ang) + bnrm * sin(ang)) * radius)
		rings.append(ring)
	for i in n - 1:
		for s in sides:
			var s1 := (s + 1) % sides
			_add_quad(st, rings[i][s], rings[i + 1][s], rings[i + 1][s1], rings[i][s1], col)


static func _add_beam(st: SurfaceTool, a: Vector3, b: Vector3, thick: float, col: Color) -> void:
	var dir := b - a
	var len := dir.length()
	if len < 0.05:
		return
	var fwd := dir / len
	var ref := Vector3.UP if absf(fwd.y) < 0.95 else Vector3.FORWARD
	var side := fwd.cross(ref).normalized() * (thick * 0.5)
	var up := side.cross(fwd).normalized() * (thick * 0.5)
	_add_quad(st, a - side + up, b - side + up, b + side + up, a + side + up, col)
	_add_quad(st, a + side - up, b + side - up, b - side - up, a - side - up, col)
	_add_quad(st, a - side - up, b - side - up, b - side + up, a - side + up, col)
	_add_quad(st, a + side + up, b + side + up, b + side - up, a + side - up, col)


static func _add_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, col: Color) -> void:
	st.set_color(col); st.add_vertex(v0)
	st.set_color(col); st.add_vertex(v1)
	st.set_color(col); st.add_vertex(v2)
	st.set_color(col); st.add_vertex(v0)
	st.set_color(col); st.add_vertex(v2)
	st.set_color(col); st.add_vertex(v3)


static func _add_oriented_box(st: SurfaceTool, center: Vector3, bas: Basis, sz: Vector3, col: Color) -> void:
	var hx := sz.x * 0.5; var hy := sz.y * 0.5; var hz := sz.z * 0.5
	var p000 := center + bas * Vector3(-hx, -hy, -hz); var p100 := center + bas * Vector3(hx, -hy, -hz)
	var p010 := center + bas * Vector3(-hx, hy, -hz);  var p110 := center + bas * Vector3(hx, hy, -hz)
	var p001 := center + bas * Vector3(-hx, -hy, hz);  var p101 := center + bas * Vector3(hx, -hy, hz)
	var p011 := center + bas * Vector3(-hx, hy, hz);   var p111 := center + bas * Vector3(hx, hy, hz)
	_add_quad(st, p001, p101, p111, p011, col)
	_add_quad(st, p100, p000, p010, p110, col)
	_add_quad(st, p000, p001, p011, p010, col)
	_add_quad(st, p101, p100, p110, p111, col)
	_add_quad(st, p010, p011, p111, p110, col)
	_add_quad(st, p000, p100, p101, p001, col)


static func _add_box(st: SurfaceTool, center: Vector3, sz: Vector3, col: Color) -> void:
	var hx := sz.x * 0.5; var hy := sz.y * 0.5; var hz := sz.z * 0.5
	var p000 := center + Vector3(-hx, -hy, -hz); var p100 := center + Vector3(hx, -hy, -hz)
	var p010 := center + Vector3(-hx, hy, -hz);  var p110 := center + Vector3(hx, hy, -hz)
	var p001 := center + Vector3(-hx, -hy, hz);  var p101 := center + Vector3(hx, -hy, hz)
	var p011 := center + Vector3(-hx, hy, hz);   var p111 := center + Vector3(hx, hy, hz)
	_add_quad(st, p001, p101, p111, p011, col)
	_add_quad(st, p100, p000, p010, p110, col)
	_add_quad(st, p000, p001, p011, p010, col)
	_add_quad(st, p101, p100, p110, p111, col)
