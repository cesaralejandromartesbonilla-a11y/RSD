## fluid_tank_mesh_builder.gd
## Constructor visual modular para el Tanque de Fluidos (375, agua por defecto).
## Incluye jaula metálica cúbica, depósito translúcido azul agua y boquilla de puerto.

class_name FluidTankMeshBuilder
extends RefCounted

const PartPortSpec = preload("res://core/part_port_spec.gd")

static var _mats_ready: bool = false
static var _mat_frame: StandardMaterial3D
static var _mat_water_glass: StandardMaterial3D
static var _mat_cap: StandardMaterial3D

static func _ensure_materials() -> void:
	if _mats_ready:
		return
	_mats_ready = true
	_mat_frame = StandardMaterial3D.new()
	_mat_frame.albedo_color = Color(0.26, 0.29, 0.34)
	_mat_frame.metallic = 0.80
	_mat_frame.roughness = 0.35

	_mat_water_glass = StandardMaterial3D.new()
	_mat_water_glass.albedo_color = Color(0.15, 0.58, 0.96, 0.72)
	_mat_water_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_water_glass.metallic = 0.10
	_mat_water_glass.roughness = 0.15

	_mat_cap = StandardMaterial3D.new()
	_mat_cap.albedo_color = PartPortSpec.get_port_color(PartPortSpec.PortType.FLUID_WATER)
	_mat_cap.metallic = 0.45
	_mat_cap.roughness = 0.35

static func build_tank_visual(cell_size: float) -> Node3D:
	_ensure_materials()
	var root := Node3D.new()
	root.name = "FluidTankVisual"

	# Tapas superior e inferior metálicas
	for y_dir in [-1.0, 1.0]:
		var cap := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(cell_size * 0.88, cell_size * 0.10, cell_size * 0.88)
		cap.mesh = box
		cap.position = Vector3(0.0, y_dir * cell_size * 0.43, 0.0)
		cap.material_override = _mat_frame
		root.add_child(cap)

	# 4 pilares esquineros de jaula protectora
	var off: float = cell_size * 0.38
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var pillar := MeshInstance3D.new()
			var pbox := BoxMesh.new()
			pbox.size = Vector3(cell_size * 0.08, cell_size * 0.82, cell_size * 0.08)
			pillar.mesh = pbox
			pillar.position = Vector3(sx * off, 0.0, sz * off)
			pillar.material_override = _mat_frame
			root.add_child(pillar)

	# Depósito cilíndrico translúcido con agua
	var body := MeshInstance3D.new()
	body.name = "WaterCore"
	var cyl := CylinderMesh.new()
	cyl.top_radius = cell_size * 0.34
	cyl.bottom_radius = cell_size * 0.34
	cyl.height = cell_size * 0.76
	body.mesh = cyl
	body.material_override = _mat_water_glass
	root.add_child(body)

	# Boquilla de puerto de agua (-X)
	for p in PartPortSpec.get_ports_for_part(375, cell_size):
		var noz := MeshInstance3D.new()
		noz.name = "Port_" + p.port_id
		var ncyl := CylinderMesh.new()
		ncyl.top_radius = cell_size * 0.06
		ncyl.bottom_radius = cell_size * 0.07
		ncyl.height = cell_size * 0.09
		noz.mesh = ncyl
		noz.position = p.local_offset
		noz.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		noz.material_override = _mat_cap
		root.add_child(noz)

	return root

static func build_data_bridge_visual(cell_size: float) -> Node3D:
	_ensure_materials()
	var root := Node3D.new()
	root.name = "DataBridgeVisual"

	var base := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(cell_size * 0.80, cell_size * 0.56, cell_size * 0.80)
	base.mesh = bbox
	base.position = Vector3(0.0, -cell_size * 0.14, 0.0)
	base.material_override = _mat_frame
	root.add_child(base)

	var core := MeshInstance3D.new()
	core.name = "DataCore"
	var cbox := BoxMesh.new()
	cbox.size = Vector3(cell_size * 0.44, cell_size * 0.24, cell_size * 0.44)
	core.mesh = cbox
	core.position = Vector3(0.0, cell_size * 0.20, 0.0)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = PartPortSpec.get_port_color(PartPortSpec.PortType.DATA_BUS)
	dmat.emission_enabled = true
	dmat.emission = dmat.albedo_color * 0.45
	core.material_override = dmat
	root.add_child(core)

	var noz := MeshInstance3D.new()
	noz.name = "Port_data_bus"
	var ncyl := CylinderMesh.new()
	ncyl.top_radius = cell_size * 0.07
	ncyl.bottom_radius = cell_size * 0.08
	ncyl.height = cell_size * 0.12
	noz.mesh = ncyl
	noz.position = Vector3(0.0, cell_size * 0.40, 0.0)
	noz.material_override = dmat
	root.add_child(noz)
	return root
