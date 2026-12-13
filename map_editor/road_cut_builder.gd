#==============================================================================
# Archivo: res://map_editor/road_cut_builder.gd
# Descripcion: TRINCHERA ABIERTA con muros de contencion para los tramos donde la
#              carretera queda por debajo del terreno pero NO hay cerro suficiente
#              para un tunel (planicies, lomas bajas, accesos a un portal).
#
#   - Muros de hormigon a cada lado cuya altura sigue el terreno REAL a lo largo de
#     la linea del muro (cada lado independiente: en una ladera un muro es alto y
#     el otro casi no existe).
#   - Excavacion Voxel de la trinchera: rejilla de esferas ENTRE los muros, desde la
#     calzada hasta pasada la superficie. No excava bajo la calzada.
#   - Se lee TODO el terreno antes de excavar (excavar cambia el terreno).
#   - Los muros usan el mismo ancho que el tunel: en el portal el muro de la
#     trinchera empalma con la boveda.
#==============================================================================
class_name RoadCutBuilder
extends RefCounted

const WALL_THICK_M: float = 0.45
const WALL_MIN_H_M: float = 0.4
const WALL_COPING_M: float = 0.15        # el muro sobresale un poco del terreno
const TUNNEL_WALL_M: float = 0.55        # igual que RoadTunnelBuilder.WALL_THICKNESS_M
const CARVE_R_M: float = 2.6
# Separacion entre esferas = 0.6 r en las tres direcciones: el escalope entre esferas es de ~10 cm.
# Con rejillas mas abiertas (1.2-1.5 r) el terreno queda como un panal de abejas.
const CARVE_STEP_M: float = 1.6
const MAX_CARVE_CALLS: int = 12000

static func build_cut_spans(
	road_node: Node3D,
	smp,
	segs: Array,
	road_half_width: float,
	ground_fn: Callable,
	carve_fn: Callable = Callable()
) -> void:
	if segs.is_empty() or not ground_fn.is_valid():
		return
	var hw: float = maxf(road_half_width + 1.25, 4.0)
	var off: float = hw + TUNNEL_WALL_M            # cara interior del muro

	# ---------- 1) leer terreno y construir muros (antes de excavar nada)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_col := Color(0.58, 0.58, 0.60)
	var cap_col := Color(0.70, 0.70, 0.72)
	var any_wall := false
	var carve_jobs: Array[Dictionary] = []

	for seg in segs:
		var i0: int = seg.i0
		var i1: int = seg.i1
		for sd_v in [-1.0, 1.0]:
			var sd: float = float(sd_v)
			var bot: Array[Vector3] = []
			var top: Array[Vector3] = []
			for i in range(i0, i1 + 1):
				var base: Vector3 = smp.pts[i] + smp.rights[i] * (sd * off)
				var gy: float = float(ground_fn.call(base.x, base.z))
				var by: float = smp.pts[i].y - 0.3
				var ty: float = maxf(gy + WALL_COPING_M, by)
				if ty - by < WALL_MIN_H_M:
					ty = by                          # sin muro en este punto
				bot.append(Vector3(base.x, by, base.z))
				top.append(Vector3(base.x, ty, base.z))
			for k in range(bot.size() - 1):
				if top[k].y - bot[k].y < 0.01 and top[k + 1].y - bot[k + 1].y < 0.01:
					continue
				var out_dir: Vector3 = smp.rights[i0 + k] * sd * WALL_THICK_M
				_add_quad(st, bot[k], bot[k + 1], top[k + 1], top[k], wall_col)                      # cara interior
				_add_quad(st, top[k], top[k + 1], top[k + 1] + out_dir, top[k] + out_dir, cap_col)   # coronacion
				any_wall = true
		# trabajos de excavacion de este tramo (se ejecutan despues)
		carve_jobs.append({"i0": i0, "i1": i1})

	if any_wall:
		st.generate_normals()
		var mesh: ArrayMesh = st.commit()
		var mi := MeshInstance3D.new()
		mi.name = "RoadCutWalls"
		mi.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.9
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
		road_node.add_child(mi)

		var sb := StaticBody3D.new()
		sb.name = "RoadCutWallBodies"
		sb.add_to_group("road")
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(mesh.get_faces())
		sh.backface_collision = true
		cs.shape = sh
		sb.add_child(cs)
		road_node.add_child(sb)

	# ---------- 2) excavar la trinchera (ya con todo el terreno leido)
	if carve_fn.is_valid():
		var calls := 0
		var a: float = maxf(off - CARVE_R_M * 0.9, 0.0)           # centros laterales: de -a a +a
		var xs: Array[float] = []
		var nx: int = maxi(1, int(ceil(2.0 * a / CARVE_STEP_M)))
		for k in range(nx + 1):
			xs.append(-a + 2.0 * a * float(k) / float(nx))
		if a < 0.1:
			xs = [0.0]
		for job in carve_jobs:
			var last_d: float = -INF
			for i in range(job["i0"], job["i1"] + 1):
				if i != job["i1"] and smp.dists[i] - last_d < CARVE_STEP_M:
					continue
				last_d = smp.dists[i]
				var p: Vector3 = smp.pts[i]
				var r: Vector3 = smp.rights[i]
				var g: float = smp.ground_c[i]
				var yc: float = p.y + CARVE_R_M - 0.3            # la fila baja roza la calzada (0.3 m por debajo)
				while yc - CARVE_R_M < g + 1.0:
					for x in xs:
						if calls >= MAX_CARVE_CALLS:
							push_warning("RoadCutBuilder: limite de excavacion alcanzado (%d); la trinchera queda incompleta." % MAX_CARVE_CALLS)
							return
						carve_fn.call(p + r * x + Vector3(0.0, yc - p.y, 0.0), CARVE_R_M)
						calls += 1
					yc += CARVE_STEP_M


static func _add_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, col: Color) -> void:
	st.set_color(col); st.add_vertex(v0)
	st.set_color(col); st.add_vertex(v1)
	st.set_color(col); st.add_vertex(v2)
	st.set_color(col); st.add_vertex(v0)
	st.set_color(col); st.add_vertex(v2)
	st.set_color(col); st.add_vertex(v3)
