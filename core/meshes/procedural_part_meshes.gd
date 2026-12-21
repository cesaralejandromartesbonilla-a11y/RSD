## procedural_part_meshes.gd
## Generadores procedurales ArrayMesh / CylinderMesh con caché para ejes, pines,
## bloques con túnel hueco, tubos y engranajes involutos.

class_name ProceduralPartMeshes
extends RefCounted

static var _axle_cache: Dictionary = {}
static var _pin_cache: Mesh = null
static var _block_cache: Dictionary = {}
static var _motor_body_cache: Dictionary = {}
static var _tube_cache: Dictionary = {}
static var _gear_cache: Dictionary = {}

static func get_axle_mesh_for_length(cell_size: float, length_in_voxels: int) -> Mesh:
	var l_clamped: int = maxi(1, length_in_voxels)
	var key := "%d_%d" % [int(round(cell_size * 1000.0)), l_clamped]
	if _axle_cache.has(key):
		return _axle_cache[key]
	var cyl := CylinderMesh.new()
	var r: float = (cell_size / 3.0) * 0.42
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = float(l_clamped) * (cell_size / 3.0) * 0.98
	cyl.radial_segments = 8
	_axle_cache[key] = cyl
	return cyl

static func get_pin_mesh(cell_size: float) -> Mesh:
	if _pin_cache != null:
		return _pin_cache
	var cyl := CylinderMesh.new()
	cyl.top_radius = cell_size * 0.075
	cyl.bottom_radius = cell_size * 0.075
	cyl.height = cell_size * 0.85
	cyl.radial_segments = 12
	_pin_cache = cyl
	return _pin_cache

static func get_chassis_block_mesh(cell_size: float) -> ArrayMesh:
	var key: int = int(round(cell_size * 1000.0))
	if _block_cache.has(key):
		return _block_cache[key]
	var mesh := build_hollow_box_mesh(Vector3.ONE * cell_size * 0.92, cell_size / 3.0)
	_block_cache[key] = mesh
	return mesh

static func get_motor_body_mesh(cell_size: float) -> ArrayMesh:
	var key: int = int(round(cell_size * 1000.0))
	if _motor_body_cache.has(key):
		return _motor_body_cache[key]
	var mesh := build_hollow_box_mesh(Vector3.ONE * cell_size * 0.88, cell_size / 3.0)
	_motor_body_cache[key] = mesh
	return mesh

static func build_hollow_box_mesh(outer_size: Vector3, bore_size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xo := outer_size.x * 0.5; var yo := outer_size.y * 0.5; var zo := outer_size.z * 0.5
	var xi := bore_size * 0.5; var yi := bore_size * 0.5
	var of0 := Vector3(-xo, yo, zo); var of1 := Vector3(xo, yo, zo); var of2 := Vector3(xo, -yo, zo); var of3 := Vector3(-xo, -yo, zo)
	var if0 := Vector3(-xi, yi, zo); var if1 := Vector3(xi, yi, zo); var if2 := Vector3(xi, -yi, zo); var if3 := Vector3(-xi, -yi, zo)
	var ob0 := Vector3(-xo, yo, -zo); var ob1 := Vector3(xo, yo, -zo); var ob2 := Vector3(xo, -yo, -zo); var ob3 := Vector3(-xo, -yo, -zo)
	var ib0 := Vector3(-xi, yi, -zo); var ib1 := Vector3(xi, yi, -zo); var ib2 := Vector3(xi, -yi, -zo); var ib3 := Vector3(-xi, -yi, -zo)
	add_quad(st, if0, of0, of1, if1); add_quad(st, if1, of1, of2, if2); add_quad(st, if2, of2, of3, if3); add_quad(st, if3, of3, of0, if0)
	add_quad(st, ib1, ob1, ob0, ib0); add_quad(st, ib2, ob2, ob1, ib1); add_quad(st, ib3, ob3, ob2, ib2); add_quad(st, ib0, ob0, ob3, ib3)
	add_quad(st, of0, ob0, ob1, of1); add_quad(st, of3, of2, ob2, ob3); add_quad(st, of1, ob1, ob2, of2); add_quad(st, ob0, of0, of3, ob3)
	add_quad(st, if0, if1, ib1, ib0); add_quad(st, ib3, ib2, if2, if3); add_quad(st, ib2, ib1, if1, if2); add_quad(st, if3, if0, ib0, ib3)
	return st.commit()

static func get_tube_mesh(r_inner: float, r_outer: float, height: float, segments: int = 16) -> ArrayMesh:
	var key := "%d_%d_%d_%d" % [int(round(r_inner * 10000.0)), int(round(r_outer * 10000.0)), int(round(height * 10000.0)), segments]
	if _tube_cache.has(key):
		return _tube_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hh := height * 0.5
	var step := TAU / float(segments)
	for i in segments:
		var a0 := float(i) * step; var a1 := float(i + 1) * step
		var c0 := cos(a0); var s0 := sin(a0); var c1 := cos(a1); var s1 := sin(a1)
		var po0 := Vector3(c0 * r_outer, hh, s0 * r_outer); var po1 := Vector3(c1 * r_outer, hh, s1 * r_outer)
		var pi0 := Vector3(c0 * r_inner, hh, s0 * r_inner); var pi1 := Vector3(c1 * r_inner, hh, s1 * r_inner)
		var qo0 := Vector3(c0 * r_outer, -hh, s0 * r_outer); var qo1 := Vector3(c1 * r_outer, -hh, s1 * r_outer)
		var qi0 := Vector3(c0 * r_inner, -hh, s0 * r_inner); var qi1 := Vector3(c1 * r_inner, -hh, s1 * r_inner)
		add_quad(st, pi0, po0, po1, pi1)
		add_quad(st, qo0, qi0, qi1, qo1)
		var n0 := Vector3(c0, 0.0, s0); var n1 := Vector3(c1, 0.0, s1)
		st.set_normal(n0); st.add_vertex(po0); st.set_normal(n1); st.add_vertex(po1); st.set_normal(n0); st.add_vertex(qo0)
		st.set_normal(n0); st.add_vertex(qo0); st.set_normal(n1); st.add_vertex(po1); st.set_normal(n1); st.add_vertex(qo1)
		st.set_normal(-n0); st.add_vertex(qi0); st.set_normal(-n1); st.add_vertex(qi1); st.set_normal(-n0); st.add_vertex(pi0)
		st.set_normal(-n0); st.add_vertex(pi0); st.set_normal(-n1); st.add_vertex(qi1); st.set_normal(-n1); st.add_vertex(pi1)
	var mesh := st.commit()
	_tube_cache[key] = mesh
	return mesh

static func get_gear_mesh(radius: int, cell_size: float) -> ArrayMesh:
	var r_clamped := clampi(radius, 1, 6)
	var key := "%d_%d" % [r_clamped, int(round(cell_size * 1000.0))]
	if _gear_cache.has(key):
		return _gear_cache[key]
	var teeth := r_clamped * 8
	var r_in := float(r_clamped) * cell_size * 0.38
	var r_out := float(r_clamped) * cell_size * 0.48
	var hh := cell_size * 0.08
	var r_bore := (cell_size / 3.0) * 0.48
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := TAU / float(teeth)
	for i in teeth:
		var a0 := float(i) * step; var a1 := a0 + step * 0.30; var a2 := a0 + step * 0.70; var a3 := a0 + step
		var p0 := Vector3(cos(a0) * r_in, hh, sin(a0) * r_in); var p1 := Vector3(cos(a1) * r_out, hh, sin(a1) * r_out)
		var p2 := Vector3(cos(a2) * r_out, hh, sin(a2) * r_out); var p3 := Vector3(cos(a3) * r_in, hh, sin(a3) * r_in)
		var q0 := Vector3(p0.x, -hh, p0.z); var q1 := Vector3(p1.x, -hh, p1.z); var q2 := Vector3(p2.x, -hh, p2.z); var q3 := Vector3(p3.x, -hh, p3.z)
		var bt0 := Vector3(cos(a0) * r_bore, hh, sin(a0) * r_bore); var bt1 := Vector3(cos(a1) * r_bore, hh, sin(a1) * r_bore)
		var bt2 := Vector3(cos(a2) * r_bore, hh, sin(a2) * r_bore); var bt3 := Vector3(cos(a3) * r_bore, hh, sin(a3) * r_bore)
		var bb0 := Vector3(bt0.x, -hh, bt0.z); var bb1 := Vector3(bt1.x, -hh, bt1.z); var bb2 := Vector3(bt2.x, -hh, bt2.z); var bb3 := Vector3(bt3.x, -hh, bt3.z)
		add_quad(st, bt0, p0, p1, bt1); add_quad(st, bt1, p1, p2, bt2); add_quad(st, bt2, p2, p3, bt3)
		add_quad(st, bb1, q1, q0, bb0); add_quad(st, bb2, q2, q1, bb1); add_quad(st, bb3, q3, q2, bb2)
		add_quad(st, p0, p1, q1, q0); add_quad(st, p1, p2, q2, q1); add_quad(st, p2, p3, q3, q2); add_quad(st, p3, p0, q0, q3)
		add_quad(st, bb1, bb0, bt0, bt1); add_quad(st, bb2, bb1, bt1, bt2); add_quad(st, bb3, bb2, bt2, bt3)
	var mesh := st.commit()
	_gear_cache[key] = mesh
	return mesh

static func add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a).normalized()
	st.set_normal(n); st.add_vertex(a); st.set_normal(n); st.add_vertex(b); st.set_normal(n); st.add_vertex(c)

static func add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a).normalized()
	st.set_normal(n); st.add_vertex(a); st.set_normal(n); st.add_vertex(b); st.set_normal(n); st.add_vertex(c)
	st.set_normal(n); st.add_vertex(a); st.set_normal(n); st.add_vertex(c); st.set_normal(n); st.add_vertex(d)
