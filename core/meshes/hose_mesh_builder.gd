## hose_mesh_builder.gd
## Constructor procedural de mangueras y conductos flexibles usando Curve3D con caída
## gravitatoria (catenaria), malla tubular extruida (SurfaceTool) y acoples metálicos.

class_name HoseMeshBuilder
extends RefCounted

const PartPortSpec = preload("res://core/part_port_spec.gd")

static var _mat_coupler: StandardMaterial3D = null
static var _mat_by_port: Dictionary = {}

static func _ensure_materials() -> void:
	if _mat_coupler == null:
		_mat_coupler = StandardMaterial3D.new()
		_mat_coupler.albedo_color = Color(0.76, 0.78, 0.82)
		_mat_coupler.metallic = 0.90
		_mat_coupler.roughness = 0.25

static func _get_hose_material(port_type: int) -> StandardMaterial3D:
	if _mat_by_port.has(port_type):
		return _mat_by_port[port_type]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = PartPortSpec.get_port_color(port_type)
	mat.metallic = 0.15
	mat.roughness = 0.55
	_mat_by_port[port_type] = mat
	return mat

## Construye una curva suave (Curve3D) entre dos puertos con salida normal y pandeo por gravedad.
static func build_catenary_curve(
	start_pos: Vector3,
	start_normal: Vector3,
	end_pos: Vector3,
	end_normal: Vector3,
	sag_factor: float = 0.22
) -> Curve3D:
	var curve := Curve3D.new()
	var dist: float = start_pos.distance_to(end_pos)
	var handle_len: float = clampf(dist * 0.35, 0.12, 0.85)
	var n0 := start_normal.normalized() if start_normal.length_squared() > 0.01 else Vector3.UP
	var n1 := end_normal.normalized() if end_normal.length_squared() > 0.01 else Vector3.UP
	var sag: float = clampf(dist * sag_factor, 0.06, 0.65)
	var mid := (start_pos + end_pos) * 0.5 + Vector3.DOWN * sag

	curve.add_point(start_pos, Vector3.ZERO, n0 * handle_len)
	curve.add_point(mid, (start_pos - end_pos).normalized() * (dist * 0.22), (end_pos - start_pos).normalized() * (dist * 0.22))
	curve.add_point(end_pos, n1 * handle_len, Vector3.ZERO)
	return curve

## Construye el nodo visual completo: tubo extruido sobre Curve3D + acoples metálicos en extremos.
static func build_hose_visual(
	start_pos: Vector3,
	start_normal: Vector3,
	end_pos: Vector3,
	end_normal: Vector3,
	port_type: int
) -> Node3D:
	_ensure_materials()
	var root := Node3D.new()
	root.name = "HoseVisual"
	if start_pos.distance_to(end_pos) < 0.04:
		return root

	var curve := build_catenary_curve(start_pos, start_normal, end_pos, end_normal)
	var radius: float = 0.042 if port_type == PartPortSpec.PortType.ITEM_DUCT else 0.024
	var tube_mesh := _extrude_tube_along_curve(curve, radius, 16, 8)

	var mi := MeshInstance3D.new()
	mi.name = "HoseTube"
	mi.mesh = tube_mesh
	mi.material_override = _get_hose_material(port_type)
	root.add_child(mi)

	# Acoples metálicos cilíndricos en ambos extremos
	for idx in range(2):
		var p: Vector3 = start_pos if idx == 0 else end_pos
		var n: Vector3 = (start_normal if idx == 0 else end_normal).normalized()
		if n.length_squared() < 0.01:
			n = Vector3.UP
		var coupler := MeshInstance3D.new()
		coupler.name = "Coupler_%d" % idx
		var cyl := CylinderMesh.new()
		cyl.top_radius = radius * 1.45
		cyl.bottom_radius = radius * 1.45
		cyl.height = 0.065
		coupler.mesh = cyl
		coupler.position = p
		coupler.basis = _basis_from_up(n)
		coupler.material_override = _mat_coupler
		root.add_child(coupler)

	root.set_meta("hose_curve", curve)
	root.set_meta("port_type", port_type)
	return root

static func _basis_from_up(up_dir: Vector3) -> Basis:
	var u := up_dir.normalized()
	var ref := Vector3.FORWARD if absf(u.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := u.cross(ref).normalized()
	var z := x.cross(u).normalized()
	return Basis(x, u, z)

static func _extrude_tube_along_curve(curve: Curve3D, radius: float, segments: int, radial_sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length: float = maxf(0.05, curve.get_baked_length())
	var rings: Array[Array] = []

	for s in range(segments + 1):
		var t: float = float(s) / float(segments)
		var d: float = t * length
		var pos: Vector3 = curve.sample_baked(d)
		var pos_next: Vector3 = curve.sample_baked(minf(length, d + 0.02))
		var tan: Vector3 = (pos_next - pos).normalized()
		if tan.length_squared() < 0.001:
			tan = Vector3.FORWARD
		var ref := Vector3.UP if absf(tan.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		var binorm := tan.cross(ref).normalized()
		var norm := binorm.cross(tan).normalized()

		var ring: Array[Vector3] = []
		for r in range(radial_sides):
			var ang: float = (float(r) / float(radial_sides)) * TAU
			var v: Vector3 = pos + (binorm * cos(ang) + norm * sin(ang)) * radius
			ring.append(v)
		rings.append(ring)

	for s in range(segments):
		var r0: Array = rings[s]
		var r1: Array = rings[s + 1]
		for r in range(radial_sides):
			var rn: int = (r + 1) % radial_sides
			st.add_vertex(r0[r]); st.add_vertex(r1[r]); st.add_vertex(r1[rn])
			st.add_vertex(r0[r]); st.add_vertex(r1[rn]); st.add_vertex(r0[rn])

	st.generate_normals()
	return st.commit()
