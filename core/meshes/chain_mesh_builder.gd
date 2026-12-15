## chain_mesh_builder.gd
## Constructor procedural de cadenas cerradas de eslabones entre dos piñones PART_GEAR_CHAIN (305).
## Usa MultiMeshInstance3D para dibujar los eslabones a lo largo del bucle cerrado (stadium)
## y permite animar su desplazamiento tangencial en tiempo real según la velocidad del piñón.

class_name ChainMeshBuilder
extends RefCounted

static var _mat_chain: StandardMaterial3D = null
static var _link_mesh: BoxMesh = null

static func _ensure_resources() -> void:
	if _mat_chain == null:
		_mat_chain = StandardMaterial3D.new()
		_mat_chain.albedo_color = Color(0.22, 0.24, 0.27)
		_mat_chain.metallic = 0.88
		_mat_chain.roughness = 0.34
	if _link_mesh == null:
		_link_mesh = BoxMesh.new()
		_link_mesh.size = Vector3(0.055, 0.032, 0.042)

## Construye un nodo ChainVisual con MultiMeshInstance3D + metadatos de bucle para animación.
static func build_chain_visual(
	pos_a: Vector3,
	pos_b: Vector3,
	axis_dir: Vector3,
	radius_m: float,
	speed_mult: float
) -> Node3D:
	_ensure_resources()
	var root := Node3D.new()
	root.name = "ChainVisual"

	var delta := pos_b - pos_a
	var dist := delta.length()
	if dist < 0.05:
		return root

	var n_axis := axis_dir.normalized()
	var dir_ab := delta.normalized()
	var perp := n_axis.cross(dir_ab).normalized()

	var r: float = maxf(0.08, radius_m)
	var straight_len: float = dist
	var arc_len: float = PI * r
	var total_len: float = 2.0 * straight_len + 2.0 * arc_len
	var link_pitch: float = 0.075
	var count: int = maxi(8, int(round(total_len / link_pitch)))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _link_mesh
	mm.instance_count = count

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ChainLinksMM"
	mmi.multimesh = mm
	mmi.material_override = _mat_chain
	root.add_child(mmi)

	var loop_data := {
		"mmi": mmi,
		"pos_a": pos_a,
		"pos_b": pos_b,
		"dir_ab": dir_ab,
		"perp": perp,
		"axis": n_axis,
		"r": r,
		"straight_len": straight_len,
		"total_len": total_len,
		"speed_mult": speed_mult,
		"phase": 0.0,
	}
	root.set_meta("chain_loop", loop_data)
	update_chain_visual(root, 0.0)
	return root

## Construye una banda envolvente continua de oruga todoterreno (zapatas anchas) entre dos ruedas extremas.
static func build_tank_track_visual(
	pos_front: Vector3,
	pos_back: Vector3,
	axis_dir: Vector3,
	radius_m: float,
	speed_mult: float
) -> Node3D:
	var track_root := build_chain_visual(pos_front, pos_back, axis_dir, radius_m, speed_mult)
	track_root.name = "TankTrackVisual"
	if track_root.has_meta("chain_loop"):
		var d: Dictionary = track_root.get_meta("chain_loop")
		var mmi: MultiMeshInstance3D = d["mmi"]
		var pad_mesh := BoxMesh.new()
		pad_mesh.size = Vector3(0.11, 0.042, 0.24)
		mmi.multimesh.mesh = pad_mesh
	return track_root

static func update_chain_visual(chain_root: Node3D, delta_rad: float) -> void:
	if chain_root == null or not chain_root.has_meta("chain_loop"):
		return
	var d: Dictionary = chain_root.get_meta("chain_loop")
	var mmi: MultiMeshInstance3D = d["mmi"]
	var mm: MultiMesh = mmi.multimesh
	var r: float = d["r"]
	var total_len: float = d["total_len"]
	var straight_len: float = d["straight_len"]
	var speed_mult: float = d["speed_mult"]

	var phase: float = fmod(float(d["phase"]) + delta_rad * r * speed_mult, total_len)
	if phase < 0.0:
		phase += total_len
	d["phase"] = phase

	var pos_a: Vector3 = d["pos_a"]
	var pos_b: Vector3 = d["pos_b"]
	var dir_ab: Vector3 = d["dir_ab"]
	var perp: Vector3 = d["perp"]
	var n_axis: Vector3 = d["axis"]
	var arc_len: float = PI * r
	var count: int = mm.instance_count

	for i in range(count):
		var s: float = fmod(phase + (float(i) / float(count)) * total_len, total_len)
		var pt: Vector3
		var tan: Vector3

		if s < straight_len:
			# Tramo superior A -> B
			pt = pos_a + perp * r + dir_ab * s
			tan = dir_ab
		elif s < straight_len + arc_len:
			# Semicírculo en B (+perp -> -perp)
			var ang: float = ((s - straight_len) / arc_len) * PI
			var radial := perp * cos(ang) + dir_ab * sin(ang)
			pt = pos_b + radial * r
			tan = (-perp * sin(ang) + dir_ab * cos(ang)).normalized()
		elif s < 2.0 * straight_len + arc_len:
			# Tramo inferior B -> A
			var u: float = s - (straight_len + arc_len)
			pt = pos_b - perp * r - dir_ab * u
			tan = -dir_ab
		else:
			# Semicírculo en A (-perp -> +perp)
			var u2: float = s - (2.0 * straight_len + arc_len)
			var ang2: float = (u2 / arc_len) * PI
			var radial2 := -perp * cos(ang2) - dir_ab * sin(ang2)
			pt = pos_a + radial2 * r
			tan = (perp * sin(ang2) - dir_ab * cos(ang2)).normalized()

		var up_vec := n_axis.cross(tan).normalized()
		var basis := Basis(tan, up_vec, n_axis).orthonormalized()
		mm.set_instance_transform(i, Transform3D(basis, pt))
