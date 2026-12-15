## engine_mesh_builder.gd
## Sub-fábrica modular para construir mallas anatómicas de motores dentro de un
## armazón cúbico con túnel pasante coaxial en Z (para el eje motriz).
## Diferencia familias: Eléctricos, Combustión, V-Engine, Rotativo y Neumático.

class_name EngineMeshBuilder
extends RefCounted

const PartPortSpec = preload("res://core/part_port_spec.gd")
static var _mats_ready: bool = false
static var _mat_electric_body: StandardMaterial3D
static var _mat_copper: StandardMaterial3D
static var _mat_combustion_body: StandardMaterial3D
static var _mat_v_block: StandardMaterial3D
static var _mat_rotary_body: StandardMaterial3D
static var _mat_pneumatic_body: StandardMaterial3D
static var _mat_aluminum: StandardMaterial3D
static var _mat_dark_iron: StandardMaterial3D
static var _mat_steel: StandardMaterial3D

static func _ensure_materials() -> void:
	if _mats_ready:
		return
	_mats_ready = true

	_mat_electric_body = _make_mat(Color(0.22, 0.45, 0.72), 0.70, 0.32)
	_mat_copper = _make_mat(Color(0.85, 0.45, 0.18), 0.90, 0.25)
	_mat_combustion_body = _make_mat(Color(0.88, 0.36, 0.10), 0.55, 0.38)
	_mat_v_block = _make_mat(Color(0.68, 0.18, 0.16), 0.65, 0.35)
	_mat_rotary_body = _make_mat(Color(0.32, 0.34, 0.38), 0.80, 0.28)
	_mat_pneumatic_body = _make_mat(Color(0.18, 0.62, 0.75), 0.60, 0.34)
	_mat_aluminum = _make_mat(Color(0.65, 0.68, 0.72), 0.85, 0.28)
	_mat_dark_iron = _make_mat(Color(0.20, 0.21, 0.24), 0.75, 0.45)
	_mat_steel = _make_mat(Color(0.78, 0.80, 0.84), 0.92, 0.20)

static func _make_mat(col: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	return m

## Construye la jerarquía visual del motor conservando el armazón cúbico y hueco pasante Z.
static func build_motor_visual(part_type: int, cell_size: float, body_mesh: Mesh, tube_mesh: Mesh) -> Node3D:
	_ensure_materials()
	var container := Node3D.new()
	var family: int = PartPortSpec.get_motor_family(part_type)

	# 1. Para motores complejos con GLB Blender importado, usar el GLB centrado en el armazón cúbico;
	# si no está importado aún (ej. headless sin .import), usar armazón procedural + detalles anatómicos.
	var glb_path: String = _get_complex_glb_path(part_type)
	if not glb_path.is_empty() and ResourceLoader.exists(glb_path):
		var scene := load(glb_path) as PackedScene
		if scene != null:
			var inst := scene.instantiate()
			inst.name = "BlenderEngineGLB"
			var s: float = cell_size / 0.5
			inst.scale = Vector3.ONE * s
			inst.position = Vector3(0.0, -0.22 * s, 0.0) # Pivote Y=0 en base -> centrado en voxel
			container.add_child(inst)
		else:
			_add_procedural_motor(container, part_type, family, cell_size, body_mesh)
	else:
		_add_procedural_motor(container, part_type, family, cell_size, body_mesh)

	# 4. Socket de salida rotatorio hueco en +Z (coaxial con eje pasante)
	var rotator := Node3D.new()
	rotator.name = "Rotator"
	var shaft_mi := MeshInstance3D.new()
	shaft_mi.mesh = tube_mesh
	shaft_mi.material_override = _mat_steel
	shaft_mi.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	shaft_mi.position = Vector3(0.0, 0.0, cell_size * 0.46)
	rotator.add_child(shaft_mi)
	container.add_child(rotator)

	# 5. Boquillas visuales para puertos auxiliares (combustible / aire)
	_add_port_nozzles(container, part_type, cell_size)
	return container

static func _get_complex_glb_path(part_type: int) -> String:
	match part_type:
		260: return "res://assets/props/motor_v_engine_repaired.glb"
		304: return "res://assets/props/motor_duke_engine_repaired.glb"
		201: return "res://assets/props/motor_rotary_v1_repaired.glb"
	return ""

static func _add_procedural_motor(container: Node3D, _part_type: int, family: int, cell_size: float, body_mesh: Mesh) -> void:
	var body_mi := MeshInstance3D.new()
	body_mi.name = "CubicFrame"
	body_mi.mesh = body_mesh
	body_mi.material_override = _get_family_material(family)
	container.add_child(body_mi)
	_add_base_mounting_plates(container, cell_size)
	match family:
		PartPortSpec.MotorFamily.ELECTRIC:
			_add_electric_details(container, cell_size)
		PartPortSpec.MotorFamily.V_ENGINE:
			_add_v_engine_details(container, cell_size)
		PartPortSpec.MotorFamily.ROTARY:
			_add_rotary_details(container, cell_size)
		PartPortSpec.MotorFamily.PNEUMATIC:
			_add_pneumatic_details(container, cell_size)
		_:
			_add_combustion_details(container, cell_size)

static func _get_family_material(family: int) -> StandardMaterial3D:
	match family:
		PartPortSpec.MotorFamily.ELECTRIC:   return _mat_electric_body
		PartPortSpec.MotorFamily.V_ENGINE:   return _mat_v_block
		PartPortSpec.MotorFamily.ROTARY:     return _mat_rotary_body
		PartPortSpec.MotorFamily.PNEUMATIC:  return _mat_pneumatic_body
	return _mat_combustion_body

static func _add_base_mounting_plates(root: Node3D, cell_size: float) -> void:
	var plate_w: float = (cell_size * 0.96 - cell_size / 3.0) * 0.5
	var plate_x: float = (cell_size / 3.0 * 0.5) + (plate_w * 0.5)
	for side in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(plate_w, cell_size * 0.08, cell_size * 0.88)
		mi.mesh = box
		mi.position = Vector3(side * plate_x, -cell_size * 0.43, 0.0)
		mi.material_override = _mat_dark_iron
		root.add_child(mi)

static func _add_electric_details(root: Node3D, cell_size: float) -> void:
	# Aletas disipadoras de aluminio + bobinado de cobre visible en costados
	for side in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var fin_box := BoxMesh.new()
		fin_box.size = Vector3(cell_size * 0.05, cell_size * 0.68, cell_size * 0.74)
		fin.mesh = fin_box
		fin.position = Vector3(side * cell_size * 0.45, 0.0, 0.0)
		fin.material_override = _mat_aluminum
		root.add_child(fin)

		var coil := MeshInstance3D.new()
		var coil_box := BoxMesh.new()
		coil_box.size = Vector3(cell_size * 0.06, cell_size * 0.34, cell_size * 0.46)
		coil.mesh = coil_box
		coil.position = Vector3(side * cell_size * 0.42, 0.0, 0.0)
		coil.material_override = _mat_copper
		root.add_child(coil)

static func _add_combustion_details(root: Node3D, cell_size: float) -> void:
	# Culata superior y colectores laterales sin invadir el hueco central
	var head := MeshInstance3D.new()
	var head_box := BoxMesh.new()
	head_box.size = Vector3(cell_size * 0.56, cell_size * 0.10, cell_size * 0.72)
	head.mesh = head_box
	head.position = Vector3(0.0, cell_size * 0.44, 0.0)
	head.material_override = _mat_aluminum
	root.add_child(head)

	for side in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var fin_box := BoxMesh.new()
		fin_box.size = Vector3(cell_size * 0.05, cell_size * 0.52, cell_size * 0.68)
		fin.mesh = fin_box
		fin.position = Vector3(side * cell_size * 0.45, 0.0, 0.0)
		fin.material_override = _mat_dark_iron
		root.add_child(fin)

static func _add_v_engine_details(root: Node3D, cell_size: float) -> void:
	# Dos bancadas inclinadas en V sobre los hombros superiores del cubo + admisión
	for side in [-1.0, 1.0]:
		var bank := MeshInstance3D.new()
		var bank_box := BoxMesh.new()
		bank_box.size = Vector3(cell_size * 0.24, cell_size * 0.20, cell_size * 0.76)
		bank.mesh = bank_box
		bank.position = Vector3(side * cell_size * 0.28, cell_size * 0.38, 0.0)
		bank.rotation = Vector3(0.0, 0.0, deg_to_rad(-side * 30.0))
		bank.material_override = _mat_aluminum
		root.add_child(bank)

	var intake := MeshInstance3D.new()
	var intake_box := BoxMesh.new()
	intake_box.size = Vector3(cell_size * 0.26, cell_size * 0.10, cell_size * 0.52)
	intake.mesh = intake_box
	intake.position = Vector3(0.0, cell_size * 0.46, 0.0)
	intake.material_override = _mat_dark_iron
	root.add_child(intake)

static func _add_rotary_details(root: Node3D, cell_size: float) -> void:
	# Carcasa trocoide superior y refuerzos laterales de aluminio
	var housing := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = cell_size * 0.20
	cyl.bottom_radius = cell_size * 0.20
	cyl.height = cell_size * 0.56
	housing.mesh = cyl
	housing.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	housing.position = Vector3(0.0, cell_size * 0.34, 0.0)
	housing.material_override = _mat_aluminum
	root.add_child(housing)

static func _add_pneumatic_details(root: Node3D, cell_size: float) -> void:
	# Acumulador de aire superior y manómetro frontal
	var tank := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = cell_size * 0.14
	cyl.bottom_radius = cell_size * 0.14
	cyl.height = cell_size * 0.68
	tank.mesh = cyl
	tank.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	tank.position = Vector3(cell_size * 0.18, cell_size * 0.36, 0.0)
	tank.material_override = _mat_aluminum
	root.add_child(tank)

static func _add_port_nozzles(root: Node3D, part_type: int, cell_size: float) -> void:
	var ports := PartPortSpec.get_ports_for_part(part_type, cell_size)
	for p in ports:
		if p.port_type == PartPortSpec.PortType.AXIS:
			continue
		var nozzle := MeshInstance3D.new()
		nozzle.name = "Port_" + p.port_id
		var cyl := CylinderMesh.new()
		cyl.top_radius = cell_size * 0.05
		cyl.bottom_radius = cell_size * 0.06
		cyl.height = cell_size * 0.08
		nozzle.mesh = cyl
		nozzle.position = p.local_offset
		if abs(p.local_normal.x) > 0.5:
			nozzle.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		nozzle.material_override = _make_mat(PartPortSpec.get_port_color(p.port_type), 0.4, 0.4)
		root.add_child(nozzle)
