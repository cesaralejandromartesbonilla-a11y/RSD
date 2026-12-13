#==============================================================================
# Archivo: res://map_editor/road_tunnel_builder.gd
# Descripcion: Generador modular de tuneles arqueados para tramos de carretera
#              que atraviesan el terreno, con portales de entrada/salida,
#              colision fisica y excavacion Voxel.
#
# v2 (terreno + curvas):
#   - Muestreo y deteccion con RoadTerrainSampler: adaptativo por giro (la boveda
#     sale curva en los giros cerrados) y terreno leido a lo ancho del tunel.
#   - Histeresis, fusion de huecos y longitud minima: ya no aparecen tuneles de
#     un par de metros ni cortes por el ruido del terreno.
#   - Boveda semielíptica (ARCH_SEGMENTS) en lugar de un poligono de 7 puntos.
#   - La excavacion Voxel cubre la SECCION del arco (3 esferas por estacion) y no
#     una esfera por muestra que dejaba las esquinas bajas del tunel macizas.
#==============================================================================
class_name RoadTunnelBuilder
extends RefCounted

const RoadTerrainSamplerScript = preload("res://map_editor/road_terrain_sampler.gd")
const RoadTerrainClassifierScript = preload("res://map_editor/road_terrain_classifier.gd")

const TUNNEL_BURIAL_M: float = 1.8
const TUNNEL_HEIGHT_M: float = 5.2
const WALL_THICKNESS_M: float = 0.55
const ARCH_SEGMENTS: int = 10


## Compatibilidad: muestrea, clasifica y construye SOLO los tuneles. Lo normal es llamar a
## RoadStructures.attach_all.
static func attach_tunnels(
	road_node: Node3D,
	curve: Curve3D,
	road_half_width: float,
	ground_height_fn: Callable,
	carve_fn: Callable = Callable()
) -> bool:
	if not ground_height_fn.is_valid():
		return false
	var hw: float = maxf(road_half_width + 1.25, 4.0)
	var smp := RoadTerrainSamplerScript.sample(curve, hw, ground_height_fn)
	if smp.pts.size() < 2:
		return false
	var segs := RoadTerrainClassifierScript.classify(smp)
	return build_tunnel_spans(road_node, smp,
		RoadTerrainClassifierScript.of_kind(segs, RoadTerrainClassifierScript.Kind.TUNNEL),
		road_half_width, carve_fn)


## Construye los tramos TUNNEL ya clasificados. Un tunel solo existe donde hay un cerro de
## verdad encima (cobertura minima en todo el abanico lateral); donde no, el clasificador
## entrega una trinchera (RoadCutBuilder) y este constructor no interviene.
static func build_tunnel_spans(
	road_node: Node3D,
	smp,
	segs: Array,
	road_half_width: float,
	carve_fn: Callable = Callable()
) -> bool:
	if segs.is_empty():
		return false
	var hw: float = maxf(road_half_width + 1.25, 4.0)
	var count: int = smp.pts.size()
	var pts: Array[Vector3] = smp.pts
	var rights: Array[Vector3] = smp.rights
	var dists: PackedFloat32Array = smp.dists

	var inner_prof: Array[Vector2] = _get_arch_profile(hw, TUNNEL_HEIGHT_M)
	var outer_prof: Array[Vector2] = _get_arch_profile(hw + WALL_THICKNESS_M, TUNNEL_HEIGHT_M + WALL_THICKNESS_M)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner_col := Color(0.36, 0.38, 0.42)
	var portal_col := Color(0.50, 0.52, 0.56)

	for seg in segs:
		var i0 := maxi(0, seg.i0)
		var i1 := mini(count - 1, seg.i1)
		if i1 <= i0:
			continue

		if carve_fn.is_valid():
			_carve_span(carve_fn, pts, rights, dists, i0, i1, hw)

		# Boveda interior y exterior a lo largo del tramo
		for i in range(i0, i1):
			for j in range(inner_prof.size() - 1):
				var ia0 := _to_world(pts[i], rights[i], inner_prof[j])
				var ib0 := _to_world(pts[i], rights[i], inner_prof[j + 1])
				var ia1 := _to_world(pts[i + 1], rights[i + 1], inner_prof[j])
				var ib1 := _to_world(pts[i + 1], rights[i + 1], inner_prof[j + 1])
				_add_quad(st, ia0, ia1, ib1, ib0, inner_col)

				var oa0 := _to_world(pts[i], rights[i], outer_prof[j])
				var ob0 := _to_world(pts[i], rights[i], outer_prof[j + 1])
				var oa1 := _to_world(pts[i + 1], rights[i + 1], outer_prof[j])
				var ob1 := _to_world(pts[i + 1], rights[i + 1], outer_prof[j + 1])
				_add_quad(st, oa0, ob0, ob1, oa1, portal_col)

		# Portales de entrada y salida (tapando el grosor del arco)
		for end_idx in [i0, i1]:
			var flip: bool = (end_idx == i1)
			for j in range(inner_prof.size() - 1):
				var ia := _to_world(pts[end_idx], rights[end_idx], inner_prof[j])
				var ib := _to_world(pts[end_idx], rights[end_idx], inner_prof[j + 1])
				var oa := _to_world(pts[end_idx], rights[end_idx], outer_prof[j])
				var ob := _to_world(pts[end_idx], rights[end_idx], outer_prof[j + 1])
				if flip:
					_add_quad(st, ia, ib, ob, oa, portal_col)
				else:
					_add_quad(st, oa, ob, ib, ia, portal_col)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "TunnelSupports"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	road_node.add_child(mi)

	var sb := StaticBody3D.new()
	sb.name = "TunnelBodies"
	sb.add_to_group("road")
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(mesh.get_faces())
	sh.backface_collision = true
	cs.shape = sh
	sb.add_child(cs)
	road_node.add_child(sb)
	return true


## Excava la SECCION del arco: 3 esferas por estacion (centro y dos laterales) cada ~2.3 m,
## interpolando entre muestras. Antes: una esfera por muestra cada 4 m, que dejaba
## "escalones" en el techo y las esquinas bajas del tunel sin excavar.
static func _carve_span(
	carve_fn: Callable,
	pts: Array[Vector3], rights: Array[Vector3], dists: PackedFloat32Array,
	i0: int, i1: int, hw: float
) -> void:
	var r_s: float = TUNNEL_HEIGHT_M * 0.5 + 0.3
	var cy: float = TUNNEL_HEIGHT_M * 0.5
	var side: float = maxf(hw - r_s, 0.0)
	var offs: Array[float] = [0.0]
	if side > 0.3:
		offs = [-side, 0.0, side]
	# Esferas muy juntas a lo largo (0.3 r): el 'escalope' entre esferas queda en ~1 cm.
	# Con 0.8 r quedaban ondas de ~70 cm en el techo y las paredes (el patron raro).
	var spacing: float = r_s * 0.3
	for i in range(i0, i1):
		var seg_len: float = maxf(dists[i + 1] - dists[i], 0.01)
		var steps: int = maxi(1, int(ceil(seg_len / spacing)))
		for k in steps:
			var t: float = float(k) / float(steps)
			var p: Vector3 = pts[i].lerp(pts[i + 1], t)
			var r: Vector3 = rights[i].lerp(rights[i + 1], t).normalized()
			for ox in offs:
				carve_fn.call(p + r * ox + Vector3(0.0, cy, 0.0), r_s)
	for ox in offs:
		carve_fn.call(pts[i1] + rights[i1] * ox + Vector3(0.0, cy, 0.0), r_s)


## Perfil de la boveda: paredes rectas hasta el arranque y semielipse hasta la clave.
static func _get_arch_profile(hw: float, h: float) -> Array[Vector2]:
	var spring: float = h * 0.45
	var rise: float = h - spring
	var prof: Array[Vector2] = [Vector2(-hw, -0.20), Vector2(-hw, spring)]
	for i in range(1, ARCH_SEGMENTS):
		var a: float = PI - PI * float(i) / float(ARCH_SEGMENTS)     # de 180 a 0 grados
		prof.append(Vector2(cos(a) * hw, spring + sin(a) * rise))
	prof.append(Vector2(hw, spring))
	prof.append(Vector2(hw, -0.20))
	return prof


static func _to_world(origin: Vector3, right: Vector3, q: Vector2) -> Vector3:
	return origin + right * q.x + Vector3(0.0, q.y, 0.0)


static func _add_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, col: Color) -> void:
	st.set_color(col); st.add_vertex(v0)
	st.set_color(col); st.add_vertex(v1)
	st.set_color(col); st.add_vertex(v2)
	st.set_color(col); st.add_vertex(v0)
	st.set_color(col); st.add_vertex(v2)
	st.set_color(col); st.add_vertex(v3)
