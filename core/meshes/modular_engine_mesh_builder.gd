## modular_engine_mesh_builder.gd
## Constructor visual para las piezas de motores de combustión modulares (370..374):
##   370 CRANKCASE : Base cárter cúbica con hueco pasante Z + muñequilla giratoria
##   371 CYLINDER  : Bloque cilindro con camisa, aletas y pistón interno animado ("Piston")
##   372 HEAD      : Culata/cubierta de válvulas con bujía y puertos admisión/escape
##   373 EXHAUST   : Colector curvado y silenciador cilíndrico
##   374 FLYWHEEL  : Volante de inercia con anillo pesado y cubo hueco pasante Z

class_name ModularEngineMeshBuilder
extends RefCounted

const PartPortSpec = preload("res://core/part_port_spec.gd")

static var _mats_ready: bool = false
static var _mat_crank_cast: StandardMaterial3D
static var _mat_cylinder_alu: StandardMaterial3D
static var _mat_head_red: StandardMaterial3D
static var _mat_steel: StandardMaterial3D
static var _mat_dark_iron: StandardMaterial3D
static var _mat_ceramic: StandardMaterial3D

static func _ensure_materials() -> void:
	if _mats_ready:
		return
	_mats_ready = true
	_mat_crank_cast = _make_mat(Color(0.24, 0.26, 0.29), 0.72, 0.44)
	_mat_cylinder_alu = _make_mat(Color(0.68, 0.71, 0.75), 0.85, 0.28)
	_mat_head_red = _make_mat(Color(0.76, 0.16, 0.14), 0.50, 0.35)
	_mat_steel = _make_mat(Color(0.80, 0.82, 0.86), 0.92, 0.20)
	_mat_dark_iron = _make_mat(Color(0.16, 0.17, 0.19), 0.78, 0.48)
	_mat_ceramic = _make_mat(Color(0.92, 0.92, 0.90), 0.10, 0.20)

static func _make_mat(col: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	return m

static func build_part_visual(part_type: int, cell_size: float, hollow_box_mesh: Mesh, tube_mesh: Mesh) -> Node3D:
	_ensure_materials()
	var root := Node3D.new()
	match part_type:
		370: _build_crankcase(root, cell_size, hollow_box_mesh, tube_mesh)
		371: _build_cylinder(root, cell_size, tube_mesh)
		372: _build_head(root, cell_size)
		373: _build_exhaust(root, cell_size)
		374: _build_flywheel(root, cell_size, tube_mesh)
	return root

static func _build_crankcase(root: Node3D, cell_size: float, hollow_box_mesh: Mesh, tube_mesh: Mesh) -> void:
	# Armazón cúbico con túnel pasante coaxial en Z (para el eje motriz)
	var body := MeshInstance3D.new()
	body.name = "CrankcaseFrame"
	body.mesh = hollow_box_mesh
	body.material_override = _mat_crank_cast
	root.add_child(body)

	# Cárter inferior reforzado (-Y)
	var sump := MeshInstance3D.new()
	var sump_box := BoxMesh.new()
	sump_box.size = Vector3(cell_size * 0.92, cell_size * 0.10, cell_size * 0.92)
	sump.mesh = sump_box
	sump.position = Vector3(0.0, -cell_size * 0.44, 0.0)
	sump.material_override = _mat_dark_iron
	root.add_child(sump)

	# Brida superior de acoplamiento para bloque cilindro (+Y) con hueco central
	for side in [-1.0, 1.0]:
		var flange := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(cell_size * 0.22, cell_size * 0.06, cell_size * 0.78)
		flange.mesh = fbox
		flange.position = Vector3(side * cell_size * 0.30, cell_size * 0.45, 0.0)
		flange.material_override = _mat_cylinder_alu
		root.add_child(flange)

	# Muñequilla giratoria del cigüeñal (coaxial Z)
	var crank_rot := Node3D.new()
	crank_rot.name = "Rotator"
	var collar := MeshInstance3D.new()
	collar.mesh = tube_mesh
	collar.material_override = _mat_steel
	collar.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	collar.position = Vector3(0.0, 0.0, cell_size * 0.46)
	crank_rot.add_child(collar)
	root.add_child(crank_rot)

	# Boquilla de combustible en -X
	for p in PartPortSpec.get_ports_for_part(370, cell_size):
		if p.port_type == PartPortSpec.PortType.AXIS:
			continue
		var noz := MeshInstance3D.new()
		noz.name = "Port_" + p.port_id
		var cyl := CylinderMesh.new()
		cyl.top_radius = cell_size * 0.05
		cyl.bottom_radius = cell_size * 0.06
		cyl.height = cell_size * 0.08
		noz.mesh = cyl
		noz.position = p.local_offset
		noz.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		noz.material_override = _make_mat(PartPortSpec.get_port_color(p.port_type), 0.4, 0.4)
		root.add_child(noz)

static func _build_cylinder(root: Node3D, cell_size: float, tube_mesh: Mesh) -> void:
	# Camisa del cilindro hueca vertical (eje Y), altura 1.02*cell_size para asentar en cárter y culata
	var sleeve := MeshInstance3D.new()
	sleeve.name = "CylinderSleeve"
	sleeve.mesh = tube_mesh
	sleeve.scale = Vector3(1.45, 5.1, 1.45)
	sleeve.material_override = _mat_dark_iron
	root.add_child(sleeve)

	# Placa base de asiento (-0.47*cell_size) y junta superior (+0.47*cell_size) para cero huecos
	for y_seat in [-0.47, 0.47]:
		var seat := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(cell_size * 0.80, cell_size * 0.08, cell_size * 0.80)
		seat.mesh = sbox
		seat.position = Vector3(0.0, y_seat * cell_size, 0.0)
		seat.material_override = _mat_dark_iron
		root.add_child(seat)

	# 4 aletas cuadradas de refrigeración en aluminio
	for i in range(4):
		var fin := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(cell_size * 0.78, cell_size * 0.06, cell_size * 0.78)
		fin.mesh = fbox
		fin.position = Vector3(0.0, -cell_size * 0.28 + float(i) * cell_size * 0.19, 0.0)
		fin.material_override = _mat_cylinder_alu
		root.add_child(fin)

	# Pistón interno animado (oscila en Y durante la marcha)
	var piston := Node3D.new()
	piston.name = "Piston"
	var crown := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = cell_size * 0.16
	pcyl.bottom_radius = cell_size * 0.16
	pcyl.height = cell_size * 0.22
	crown.mesh = pcyl
	crown.material_override = _mat_steel
	piston.add_child(crown)
	root.add_child(piston)

static func _build_head(root: Node3D, cell_size: float) -> void:
	# Bloque base de culata (aluminio) extendido hasta -0.51*cell_size para sellar sobre el cilindro
	var base := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(cell_size * 0.82, cell_size * 0.56, cell_size * 0.82)
	base.mesh = bbox
	base.position = Vector3(0.0, -cell_size * 0.23, 0.0)
	base.material_override = _mat_cylinder_alu
	root.add_child(base)

	# Tapa de balancines roja superior
	var cover := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(cell_size * 0.72, cell_size * 0.28, cell_size * 0.74)
	cover.mesh = cbox
	cover.position = Vector3(0.0, cell_size * 0.18, 0.0)
	cover.material_override = _mat_head_red
	root.add_child(cover)

	# Bujía cerámica superior inclinada
	var plug := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = cell_size * 0.045
	pcyl.bottom_radius = cell_size * 0.045
	pcyl.height = cell_size * 0.24
	plug.mesh = pcyl
	plug.position = Vector3(cell_size * 0.16, cell_size * 0.32, 0.0)
	plug.rotation = Vector3(0.0, 0.0, deg_to_rad(-18.0))
	plug.material_override = _mat_ceramic
	root.add_child(plug)

static func _build_exhaust(root: Node3D, cell_size: float) -> void:
	# Colector + silenciador cilíndrico a lo largo de Z
	var muffler := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = cell_size * 0.18
	cyl.bottom_radius = cell_size * 0.18
	cyl.height = cell_size * 0.82
	muffler.mesh = cyl
	muffler.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	muffler.material_override = _mat_dark_iron
	root.add_child(muffler)

	var tip := MeshInstance3D.new()
	var tcyl := CylinderMesh.new()
	tcyl.top_radius = cell_size * 0.09
	tcyl.bottom_radius = cell_size * 0.09
	tcyl.height = cell_size * 0.24
	tip.mesh = tcyl
	tip.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	tip.position = Vector3(0.0, 0.0, cell_size * 0.45)
	tip.material_override = _mat_steel
	root.add_child(tip)

static func _build_flywheel(root: Node3D, cell_size: float, tube_mesh: Mesh) -> void:
	var rotator := Node3D.new()
	rotator.name = "Rotator"
	var disc := MeshInstance3D.new()
	disc.mesh = tube_mesh
	disc.scale = Vector3(2.2, 1.1, 2.2)
	disc.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	disc.material_override = _mat_dark_iron
	rotator.add_child(disc)
	root.add_child(rotator)
