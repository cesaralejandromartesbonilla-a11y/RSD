## suspension_mesh_builder.gd
## Constructores anatómicos para Suspensiones (muelle helicoidal 3D + vástago telescópico),
## Frenos (disco + pinza), Pistones hidráulicos y Cabina/Asiento (respaldo + volante).

class_name SuspensionMeshBuilder
extends RefCounted

const PartPortSpec = preload("res://core/part_port_spec.gd")

static var _mats_ready: bool = false
static var _mat_chrome: StandardMaterial3D
static var _mat_dark: StandardMaterial3D
static var _mat_red: StandardMaterial3D
static var _mat_seat: StandardMaterial3D
static var _helix_cache: Dictionary = {}

static func _ensure_materials() -> void:
	if _mats_ready:
		return
	_mats_ready = true
	_mat_chrome = _make_mat(Color(0.84, 0.86, 0.90), 0.94, 0.16)
	_mat_dark = _make_mat(Color(0.20, 0.22, 0.25), 0.78, 0.40)
	_mat_red = _make_mat(Color(0.84, 0.16, 0.14), 0.40, 0.35)
	_mat_seat = _make_mat(Color(0.14, 0.15, 0.18), 0.10, 0.75)

static func _make_mat(col: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	return m

## Construye suspensión de doble horquilla de 1 bloque exacto:
## 2 placas extremas (-Z chasis, +Z rueda), 4 brazos (2 adelante, 2 atrás) y cardán central con juntas.
static func build_suspension_visual(part_type: int, cell_size: float) -> Node3D:
	_ensure_materials()
	if part_type == 377:
		return _build_trophy_suspension_visual(cell_size)
	var root := Node3D.new()
	root.name = "SuspensionVisual"

	var arm_color := _get_spring_color(part_type)
	var mat_arm := _make_mat(arm_color, 0.45, 0.35)
	var span_z: float = cell_size * 0.90 # Longitud total <= 1 bloque (0.5m)
	var half_z: float = span_z * 0.5
	var arm_x: float = cell_size * 0.28  # Separación adelante (+X) / atrás (-X)
	var arm_y: float = cell_size * 0.26  # Separación superior (+Y) / inferior (-Y)

	# 1. Dos placas/horquillas de montaje en los extremos (-Z y +Z) con marco abierto para el cardán
	for idx in range(2):
		var z_pos: float = -half_z if idx == 0 else half_z
		var mount := Node3D.new()
		mount.name = "MountInner" if idx == 0 else "MountOuter"
		mount.position = Vector3(0.0, 0.0, z_pos)
		# Pilares laterales (-X y +X) + travesaños superior/inferior (-Y y +Y) dejando el centro libre
		for sx in [-1.0, 1.0]:
			var pillar := MeshInstance3D.new()
			var pbox := BoxMesh.new()
			pbox.size = Vector3(cell_size * 0.12, cell_size * 0.72, cell_size * 0.10)
			pillar.mesh = pbox
			pillar.position = Vector3(sx * arm_x, 0.0, 0.0)
			pillar.material_override = _mat_dark
			mount.add_child(pillar)
		for sy in [-1.0, 1.0]:
			var bar := MeshInstance3D.new()
			var bbox := BoxMesh.new()
			bbox.size = Vector3(arm_x * 2.0 + cell_size * 0.12, cell_size * 0.10, cell_size * 0.10)
			bar.mesh = bbox
			bar.position = Vector3(0.0, sy * arm_y, 0.0)
			bar.material_override = _mat_dark
			mount.add_child(bar)
		root.add_child(mount)

	# 2. Cuatro brazos longitudinales (2 adelante +X, 2 atrás -X; arriba +Y y abajo -Y)
	var arm_idx: int = 0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var arm := MeshInstance3D.new()
			arm.name = "Arm_%d" % arm_idx
			var ac := CylinderMesh.new()
			ac.top_radius = cell_size * 0.055
			ac.bottom_radius = cell_size * 0.055
			ac.height = span_z
			arm.mesh = ac
			arm.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
			arm.position = Vector3(sx * arm_x, sy * arm_y, 0.0)
			arm.material_override = mat_arm if sy > 0.0 else _mat_dark
			root.add_child(arm)
			arm_idx += 1

	# 3. Cardán central: CardanPivot (inclinación) -> CardanSpin (giro puro sobre eje Z)
	var cardan_pivot := Node3D.new()
	cardan_pivot.name = "CardanPivot"
	var cardan_rot := Node3D.new()
	cardan_rot.name = "CardanRotator"
	var cardan := MeshInstance3D.new()
	cardan.name = "CardanShaft"
	var ccyl := CylinderMesh.new()
	ccyl.top_radius = cell_size * 0.042
	ccyl.bottom_radius = cell_size * 0.042
	ccyl.height = cell_size * 0.96
	cardan.mesh = ccyl
	cardan.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	cardan.material_override = _mat_chrome
	cardan_rot.add_child(cardan)
	cardan_pivot.add_child(cardan_rot)
	root.add_child(cardan_pivot)

	for j_idx in range(2):
		var j_z: float = -cell_size * 0.34 if j_idx == 0 else cell_size * 0.34
		var joint := MeshInstance3D.new()
		joint.name = "UJoint_%d" % j_idx
		var jbox := BoxMesh.new()
		jbox.size = Vector3(cell_size * 0.13, cell_size * 0.13, cell_size * 0.11)
		joint.mesh = jbox
		joint.position = Vector3(0.0, 0.0, j_z)
		joint.material_override = _mat_dark
		root.add_child(joint)

	root.set_meta("susp_span_z", span_z)
	root.set_meta("susp_arm_x", arm_x)
	root.set_meta("susp_arm_y", arm_y)
	return root

static func _orient_cylinder_between(node: Node3D, p_a: Vector3, p_b: Vector3, base_len: float) -> void:
	var diff := p_b - p_a
	var dist := diff.length()
	if dist < 0.001:
		return
	var dir := diff / dist
	node.position = (p_a + p_b) * 0.5
	var ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(dir).normalized()
	var z := x.cross(dir).normalized()
	# CylinderMesh apunta a lo largo de su eje Y local -> Y = dir
	node.basis = Basis(x, dir, z)
	node.scale = Vector3(1.0, dist / maxf(0.01, base_len), 1.0)

static func _build_trophy_suspension_visual(cell_size: float) -> Node3D:
	var root := Node3D.new()
	root.name = "SuspensionVisual"
	var span_z: float = cell_size * 0.96
	var half_z: float = span_z * 0.5

	# 1. Tubo horizontal superior del chasis
	var top_rail := MeshInstance3D.new()
	top_rail.name = "TopRail"
	var tr_cyl := CylinderMesh.new()
	tr_cyl.top_radius = cell_size * 0.068
	tr_cyl.bottom_radius = cell_size * 0.068
	tr_cyl.height = span_z
	top_rail.mesh = tr_cyl
	top_rail.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	top_rail.position = Vector3(0.0, cell_size * 0.26, 0.0)
	top_rail.material_override = _mat_dark
	root.add_child(top_rail)

	# 2. Brazo de arrastre diagonal (Trailing Arm)
	var base_arm_len: float = span_z * 1.08
	var arm := MeshInstance3D.new()
	arm.name = "TrailingArm"
	var arm_cyl := CylinderMesh.new()
	arm_cyl.top_radius = cell_size * 0.060
	arm_cyl.bottom_radius = cell_size * 0.060
	arm_cyl.height = base_arm_len
	arm.mesh = arm_cyl
	arm.material_override = _mat_dark
	root.add_child(arm)

	# 3. Amortiguador azul vertical + vástago telescópico hacia el centro del brazo
	var mat_shock := _make_mat(Color(0.10, 0.34, 0.68), 0.45, 0.35)
	var shock_body := MeshInstance3D.new()
	shock_body.name = "ShockBody"
	var sb_cyl := CylinderMesh.new()
	sb_cyl.top_radius = cell_size * 0.065
	sb_cyl.bottom_radius = cell_size * 0.065
	sb_cyl.height = cell_size * 0.22
	shock_body.mesh = sb_cyl
	shock_body.material_override = mat_shock
	root.add_child(shock_body)

	var shock_rod := MeshInstance3D.new()
	shock_rod.name = "ShockRod"
	var sr_cyl := CylinderMesh.new()
	sr_cyl.top_radius = cell_size * 0.028
	sr_cyl.bottom_radius = cell_size * 0.028
	sr_cyl.height = cell_size * 0.22
	shock_rod.mesh = sr_cyl
	shock_rod.material_override = _mat_chrome
	root.add_child(shock_rod)

	root.set_meta("susp_style", "trophy")
	root.set_meta("susp_span_z", span_z)
	root.set_meta("susp_cell_size", cell_size)
	root.set_meta("susp_arm_len", base_arm_len)
	_update_trophy_compression(root, 0.0, true, true)
	return root

static func _update_trophy_compression(susp_root: Node3D, ratio_or_dy: float, is_meters: bool, outer_is_pos_z: bool) -> void:
	var c: float = float(susp_root.get_meta("susp_cell_size", 0.5))
	var span_z: float = float(susp_root.get_meta("susp_span_z", c * 0.96))
	var base_arm_len: float = float(susp_root.get_meta("susp_arm_len", span_z * 1.08))
	var half_z: float = span_z * 0.5
	var dy: float = clampf(ratio_or_dy if is_meters else ratio_or_dy * 0.24, -0.25, 0.25)

	var z_pivot: float = -half_z if outer_is_pos_z else half_z
	var z_hub: float = half_z if outer_is_pos_z else -half_z
	var p_pivot := Vector3(0.0, c * 0.18, z_pivot)
	var p_hub := Vector3(0.0, -c * 0.20 + dy, z_hub)
	var p_mid := (p_pivot + p_hub) * 0.5
	var p_top := Vector3(0.0, c * 0.26, 0.0)

	var arm := susp_root.get_node_or_null("TrailingArm") as Node3D
	if arm != null:
		_orient_cylinder_between(arm, p_pivot, p_hub, base_arm_len)

	var dir_s := (p_mid - p_top)
	var len_s := maxf(0.04, dir_s.length())
	var s_dir := dir_s / len_s
	var shock_body := susp_root.get_node_or_null("ShockBody") as Node3D
	if shock_body != null:
		_orient_cylinder_between(shock_body, p_top, p_top + s_dir * minf(c * 0.20, len_s * 0.65), c * 0.22)
	var shock_rod := susp_root.get_node_or_null("ShockRod") as Node3D
	if shock_rod != null:
		_orient_cylinder_between(shock_rod, p_top + s_dir * minf(c * 0.12, len_s * 0.4), p_mid, c * 0.22)

static func set_suspension_compression(susp_root: Node3D, ratio_or_dy: float, is_meters: bool = false, outer_is_pos_z: bool = true) -> void:
	if susp_root == null:
		return
	if str(susp_root.get_meta("susp_style", "cardan")) == "trophy":
		_update_trophy_compression(susp_root, ratio_or_dy, is_meters, outer_is_pos_z)
		return
	var span_z: float = float(susp_root.get_meta("susp_span_z", 0.45))
	var arm_x: float = float(susp_root.get_meta("susp_arm_x", 0.14))
	var arm_y: float = float(susp_root.get_meta("susp_arm_y", 0.13))
	var half_z: float = span_z * 0.5
	var dy: float = clampf(ratio_or_dy if is_meters else ratio_or_dy * 0.14, -0.15, 0.15)

	var dy_neg_z: float = 0.0 if outer_is_pos_z else dy
	var dy_pos_z: float = dy if outer_is_pos_z else 0.0

	var mount_in := susp_root.get_node_or_null("MountInner") as Node3D
	if mount_in != null:
		mount_in.position.y = dy_neg_z
	var mount_out := susp_root.get_node_or_null("MountOuter") as Node3D
	if mount_out != null:
		mount_out.position.y = dy_pos_z

	var arm_idx: int = 0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var arm := susp_root.get_node_or_null("Arm_%d" % arm_idx) as Node3D
			if arm != null:
				var p_a := Vector3(sx * arm_x, sy * arm_y + dy_neg_z, -half_z)
				var p_b := Vector3(sx * arm_x, sy * arm_y + dy_pos_z, half_z)
				_orient_cylinder_between(arm, p_a, p_b, span_z)
			arm_idx += 1

	var cardan_pivot := susp_root.get_node_or_null("CardanPivot") as Node3D
	if cardan_pivot != null:
		var c_a := Vector3(0.0, dy_neg_z, -half_z)
		var c_b := Vector3(0.0, dy_pos_z, half_z)
		var c_dir := (c_b - c_a).normalized()
		cardan_pivot.position = (c_a + c_b) * 0.5
		var ref_c := Vector3.UP if absf(c_dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var cx := ref_c.cross(c_dir).normalized()
		var cy := c_dir.cross(cx).normalized()
		# CardanShaft apunta a lo largo de Z local de CardanPivot -> Z = c_dir
		cardan_pivot.basis = Basis(cx, cy, c_dir)
		cardan_pivot.scale = Vector3(1.0, 1.0, (c_b - c_a).length() / maxf(0.01, span_z))

	var uj0 := susp_root.get_node_or_null("UJoint_0") as Node3D
	if uj0 != null:
		uj0.position.y = lerpf(dy_neg_z, dy_pos_z, 0.16)
	var uj1 := susp_root.get_node_or_null("UJoint_1") as Node3D
	if uj1 != null:
		uj1.position.y = lerpf(dy_neg_z, dy_pos_z, 0.84)

static func _get_spring_color(part_type: int) -> Color:
	match part_type:
		76, 132, 130: return Color(0.95, 0.75, 0.12) # Media / Street
		75, 302, 298, 303: return Color(0.90, 0.20, 0.15) # Dura / Racing
	return Color(0.20, 0.55, 0.92) # Estándar

static func _get_helix_mesh(radius: float, wire_r: float, height: float, turns: float) -> ArrayMesh:
	var key := "%d_%d" % [int(round(radius * 1000.0)), int(round(height * 1000.0))]
	if _helix_cache.has(key):
		return _helix_cache[key]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps: int = 72
	var sides: int = 6
	var rings: Array[Array] = []

	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		var ang: float = t * turns * TAU
		var y: float = (t - 0.5) * height
		var center := Vector3(cos(ang) * radius, y, sin(ang) * radius)
		var tan := Vector3(-sin(ang) * radius * turns * TAU, height, cos(ang) * radius * turns * TAU).normalized()
		var radial := Vector3(cos(ang), 0.0, sin(ang)).normalized()
		var binorm := tan.cross(radial).normalized()
		var ring: Array[Vector3] = []
		for s in range(sides):
			var sa: float = (float(s) / float(sides)) * TAU
			ring.append(center + (radial * cos(sa) + binorm * sin(sa)) * wire_r)
		rings.append(ring)

	for i in range(steps):
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for s in range(sides):
			var sn: int = (s + 1) % sides
			st.add_vertex(r0[s]); st.add_vertex(r1[s]); st.add_vertex(r1[sn])
			st.add_vertex(r0[s]); st.add_vertex(r1[sn]); st.add_vertex(r0[sn])

	st.generate_normals()
	var mesh := st.commit()
	_helix_cache[key] = mesh
	return mesh

## Construye freno de disco ventilado con pinza (color según tier) y boquilla hidráulica.
static func build_brake_visual(cell_size: float, part_type: int = 235) -> Node3D:
	_ensure_materials()
	var root := Node3D.new()
	root.name = "BrakeVisual"

	var disc := MeshInstance3D.new()
	var dcyl := CylinderMesh.new()
	dcyl.top_radius = cell_size * 0.36
	dcyl.bottom_radius = cell_size * 0.36
	dcyl.height = cell_size * 0.12
	disc.mesh = dcyl
	disc.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	disc.material_override = _mat_chrome
	root.add_child(disc)

	var caliper := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(cell_size * 0.24, cell_size * 0.32, cell_size * 0.22)
	caliper.mesh = cbox
	caliper.position = Vector3(-cell_size * 0.28, cell_size * 0.12, 0.0)
	var cal_col := Color(0.84, 0.16, 0.14) if part_type == 235 else (Color(0.95, 0.50, 0.10) if part_type == 236 else Color(0.92, 0.80, 0.15))
	caliper.material_override = _make_mat(cal_col, 0.40, 0.35)
	root.add_child(caliper)

	var noz := MeshInstance3D.new()
	noz.name = "Port_hydraulic_in"
	var ncyl := CylinderMesh.new()
	ncyl.top_radius = cell_size * 0.05
	ncyl.bottom_radius = cell_size * 0.05
	ncyl.height = cell_size * 0.08
	noz.mesh = ncyl
	noz.position = Vector3(-cell_size * 0.44, 0.0, 0.0)
	noz.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
	noz.material_override = _make_mat(PartPortSpec.get_port_color(PartPortSpec.PortType.FLUID_HYDRAULIC), 0.4, 0.4)
	root.add_child(noz)
	return root

## Construye pistón hidráulico telescópico multietapa (camisa + 2 etapas intermedias + vástago).
static func build_piston_visual(cell_size: float, part_type: int = 92) -> Node3D:
	_ensure_materials()
	var root := Node3D.new()
	root.name = "PistonActuatorVisual"

	var bcol := Color(0.20, 0.22, 0.25) if part_type == 92 else (Color(0.16, 0.42, 0.72) if part_type == 139 else Color(0.75, 0.55, 0.14))
	var mat_b := _make_mat(bcol, 0.72, 0.36)

	# Etapa 0: Camisa base fija (-0.45..+0.05)
	var barrel := MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = cell_size * 0.20
	bcyl.bottom_radius = cell_size * 0.20
	bcyl.height = cell_size * 0.54
	barrel.mesh = bcyl
	barrel.position = Vector3(0.0, -cell_size * 0.18, 0.0)
	barrel.material_override = mat_b
	root.add_child(barrel)

	# Etapas telescópicas intermedias (Stage1, Stage2) con radios decrecientes
	for s_idx in range(2):
		var st := MeshInstance3D.new()
		st.name = "PistonStage_%d" % s_idx
		var scyl := CylinderMesh.new()
		var r_st: float = cell_size * (0.155 if s_idx == 0 else 0.120)
		scyl.top_radius = r_st
		scyl.bottom_radius = r_st
		scyl.height = cell_size * 0.52
		st.mesh = scyl
		st.position = Vector3(0.0, -cell_size * 0.10, 0.0)
		st.material_override = _mat_dark if s_idx == 0 else mat_b
		root.add_child(st)

	# Etapa final: Vástago cromado + cabeza
	var rod := MeshInstance3D.new()
	rod.name = "PistonRod"
	var rcyl := CylinderMesh.new()
	rcyl.top_radius = cell_size * 0.085
	rcyl.bottom_radius = cell_size * 0.085
	rcyl.height = cell_size * 0.52
	rod.mesh = rcyl
	rod.position = Vector3(0.0, cell_size * 0.16, 0.0)
	rod.material_override = _mat_chrome
	root.add_child(rod)
	return root

static func update_telescopic_piston(pvis: Node3D, cur_ext: float, base_rod_y: float) -> void:
	if pvis == null:
		return
	var ext: float = maxf(0.0, cur_ext)
	var st0 := pvis.get_node_or_null("PistonStage_0") as Node3D
	var st1 := pvis.get_node_or_null("PistonStage_1") as Node3D
	var rod := pvis.get_node_or_null("PistonRod") as Node3D
	if st0 != null:
		st0.position.y = -0.05 + ext * 0.34
	if st1 != null:
		st1.position.y = -0.02 + ext * 0.67
	if rod != null:
		rod.position.y = base_rod_y + ext

## Construye asiento de cabina con respaldo ergonómico, columna y volante.
static func build_seat_visual(cell_size: float) -> Node3D:
	_ensure_materials()
	var root := Node3D.new()
	root.name = "SeatVisual"

	var base := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(cell_size * 0.78, cell_size * 0.16, cell_size * 0.80)
	base.mesh = bbox
	base.position = Vector3(0.0, -cell_size * 0.34, 0.0)
	base.material_override = _mat_seat
	root.add_child(base)

	var back := MeshInstance3D.new()
	var bkbox := BoxMesh.new()
	bkbox.size = Vector3(cell_size * 0.74, cell_size * 0.74, cell_size * 0.16)
	back.mesh = bkbox
	back.position = Vector3(0.0, cell_size * 0.06, cell_size * 0.32)
	back.rotation = Vector3(deg_to_rad(10.0), 0.0, 0.0)
	back.material_override = _mat_seat
	root.add_child(back)

	# Columna y aro del volante frontal (-Z)
	var col_m := MeshInstance3D.new()
	var ccyl := CylinderMesh.new()
	ccyl.top_radius = cell_size * 0.05
	ccyl.bottom_radius = cell_size * 0.05
	ccyl.height = cell_size * 0.38
	col_m.mesh = ccyl
	col_m.position = Vector3(0.0, cell_size * 0.04, -cell_size * 0.34)
	col_m.rotation = Vector3(deg_to_rad(-55.0), 0.0, 0.0)
	col_m.material_override = _mat_dark
	root.add_child(col_m)

	var wheel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = cell_size * 0.14
	torus.outer_radius = cell_size * 0.19
	wheel.mesh = torus
	wheel.position = Vector3(0.0, cell_size * 0.16, -cell_size * 0.20)
	wheel.rotation = Vector3(deg_to_rad(35.0), 0.0, 0.0)
	wheel.material_override = _mat_red
	root.add_child(wheel)
	return root
