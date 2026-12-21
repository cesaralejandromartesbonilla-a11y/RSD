## road_v3_mesh_builder.gd
## Generación de mallas 3D, colisionadores StaticBody3D y guardarraíles
## para carreteras V3 (perfil estándar y modo escalones/peralte por velocidad).

class_name RoadV3MeshBuilder
extends RefCounted

const RoadMeshBuilderScript = preload("res://map_editor/road_mesh_builder.gd")
const ROAD_Y: float = 0.19

static func add_mesh_and_body(parent: Node3D, mesh: ArrayMesh, material: Material, cfg: Dictionary = {}) -> void:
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

static func build_road_mesh(st, parent: Node3D, cfg: Dictionary = {}, profile_fn: Callable = Callable()) -> void:
	if st.use_tiers:
		build_tier_mesh(st, parent, cfg, profile_fn)
		return

	var n: int = st.smp_s.size()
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
	var segs: int = n if st.closed else n - 1
	for k in segs:
		var k1: int = (k + 1) % n if st.closed else k + 1
		var va: float = st.smp_s[k] * uv_scale_v
		var vb: float = (st.total_length if (st.closed and k == n - 1) else st.smp_s[k1]) * uv_scale_v
		var pa: Array[Vector3] = rings[k]
		var pb: Array[Vector3] = rings[k1]
		for p in range(num_prof - 1):
			var ua: float = profile[p]["u"]
			var ub: float = profile[p + 1]["u"]
			surf.set_uv(Vector2(ua, va)); surf.add_vertex(pa[p])
			surf.set_uv(Vector2(ua, vb)); surf.add_vertex(pb[p])
			surf.set_uv(Vector2(ub, vb)); surf.add_vertex(pb[p + 1])
			surf.set_uv(Vector2(ua, va)); surf.add_vertex(pa[p])
			surf.set_uv(Vector2(ub, vb)); surf.add_vertex(pb[p + 1])
			surf.set_uv(Vector2(ub, va)); surf.add_vertex(pa[p + 1])

	surf.generate_normals()
	surf.generate_tangents()
	add_mesh_and_body(parent, surf.commit(), RoadMeshBuilderScript.get_material_for_config(cfg), cfg)

static func strip_color(s: int, nb: int, sub: int, flags: int, sat_mask: int, left_inner: bool, is_dirt: bool = false) -> Color:
	if s >= 2 and s <= nb + 1:
		var j := s - 2
		var ti_sub := j if left_inner else nb - 1 - j
		var ti := floori(float(ti_sub) / float(sub))
		if sat_mask & (1 << ti):
			return Color(0.65, 0.30, 0.80)
		if flags & 1:
			return Color(0.90, 0.15, 0.15)
		if flags & 2:
			return Color(0.95, 0.55, 0.10)
		var t_sub := float(ti_sub) / maxf(float(nb - 1), 1.0)
		if is_dirt:
			return Color(0.50, 0.37, 0.24).lerp(Color(0.36, 0.26, 0.17), t_sub)
		return Color(0.46, 0.46, 0.49).lerp(Color(0.18, 0.18, 0.21), t_sub)
	if s == 1 or s == nb + 2:
		return Color(0.38, 0.28, 0.19) if is_dirt else Color(0.88, 0.88, 0.90)
	return Color(0.35, 0.32, 0.28)

static func build_tier_mesh(st, parent: Node3D, cfg: Dictionary = {}, profile_fn: Callable = Callable()) -> void:
	var is_dirt: bool = str(cfg.get("surface_type", "asphalt")) == "dirt"
	var n: int = st.smp_s.size()
	var sub: int = maxi(1, st.tier_substeps)
	var nb: int = st.tier_v.size() * sub
	var strips := nb + 4
	var per_row := strips * 2
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for k in n:
		var c := Vector3(st.smp_p[k].x, st.smp_y[k], st.smp_p[k].y)
		var prof: PackedVector2Array = profile_fn.call(st, k)
		var left_inner: bool = st.smp_kappa[k] >= 0.0
		for s in strips:
			var d := prof[s + 1] - prof[s]
			var n2 := Vector2(-d.y, d.x).normalized()
			var nrm: Vector3 = st.smp_r[k] * n2.x + st.smp_u[k] * n2.y
			var col := strip_color(s, nb, sub, st.smp_flags[k], st.smp_sat[k], left_inner, is_dirt)
			for side in 2:
				var q := prof[s + side]
				verts.append(c + st.smp_r[k] * q.x + st.smp_u[k] * (q.y + ROAD_Y))
				norms.append(nrm)
				cols.append(col)
	var rows := n if st.closed else n - 1
	for k in rows:
		var k1: int = (k + 1) % n if st.closed else k + 1
		for s in strips:
			var a := k * per_row + s * 2
			var bb := a + 1
			var c2 := k1 * per_row + s * 2
			var d2 := c2 + 1
			idx.append_array(PackedInt32Array([a, c2, d2, a, d2, bb]))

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
	add_mesh_and_body(parent, mesh, mat, cfg)

static func build_rails(st, parent: Node3D, outer_pt_fn: Callable = Callable()) -> void:
	var n: int = st.smp_s.size()
	var faces := PackedVector3Array()
	var rail_offset: float = st.road_half_width + 1.25
	for k in (n if st.closed else n - 1):
		if absf(st.smp_kappa[k]) < 1.0 / st.rail_radius_threshold:
			continue
		var sd := 1.0 if st.smp_kappa[k] > 0.0 else -1.0
		var k1: int = (k + 1) % n if st.closed else k + 1
		var p0: Vector3
		var p1: Vector3
		if st.use_tiers:
			p0 = outer_pt_fn.call(st, k, sd)
			p1 = outer_pt_fn.call(st, k1, sd)
		else:
			p0 = Vector3(st.smp_p[k].x, st.smp_y[k], st.smp_p[k].y) + st.smp_r[k] * (sd * rail_offset) + st.smp_u[k] * 0.28
			p1 = Vector3(st.smp_p[k1].x, st.smp_y[k1], st.smp_p[k1].y) + st.smp_r[k1] * (sd * rail_offset) + st.smp_u[k1] * 0.28
		var up := Vector3.UP * 0.9
		faces.append_array(PackedVector3Array([p0, p1, p1 + up, p0, p1 + up, p0 + up]))
	if faces.is_empty():
		return
	var st_tool := SurfaceTool.new()
	st_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in faces:
		st_tool.add_vertex(v)
	st_tool.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "RoadGuardrails"
	mi.mesh = st_tool.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.78, 0.82)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	parent.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "RoadGuardrailBody"
	body.add_to_group("road")
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
