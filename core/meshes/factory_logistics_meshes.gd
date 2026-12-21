## factory_logistics_meshes.gd
## Mallas procedurales para logística de factoría (cinta, zona de venta y tolva).

class_name FactoryLogisticsMeshes
extends RefCounted

static func create_conveyor_belt_visual(cell_size: float, mat_steel: Material, mat_dark_metal: Material, mat_structure: Material) -> Node3D:
	var node := Node3D.new()
	node.name = "ConveyorVisual"

	var frame_mi := MeshInstance3D.new()
	frame_mi.name = "BeltFrame"
	var f_box := BoxMesh.new()
	f_box.size = Vector3(cell_size * 0.92, cell_size * 0.30, cell_size * 0.95)
	frame_mi.mesh = f_box
	frame_mi.position = Vector3(0.0, -cell_size * 0.25, 0.0)
	frame_mi.material_override = mat_dark_metal
	node.add_child(frame_mi)

	var belt_mi := MeshInstance3D.new()
	belt_mi.name = "BeltSurface"
	var b_box := BoxMesh.new()
	b_box.size = Vector3(cell_size * 0.76, cell_size * 0.06, cell_size * 0.92)
	belt_mi.mesh = b_box
	var mat_belt := StandardMaterial3D.new()
	mat_belt.albedo_color = Color(0.12, 0.13, 0.15)
	mat_belt.roughness = 0.85
	belt_mi.material_override = mat_belt
	node.add_child(belt_mi)

	var arrow_mi := MeshInstance3D.new()
	var a_mesh := PrismMesh.new()
	a_mesh.size = Vector3(cell_size * 0.30, cell_size * 0.30, cell_size * 0.02)
	arrow_mi.mesh = a_mesh
	arrow_mi.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	arrow_mi.position = Vector3(0.0, 0.035, 0.0)
	var mat_arrow := StandardMaterial3D.new()
	mat_arrow.albedo_color = Color(0.95, 0.85, 0.20)
	arrow_mi.material_override = mat_arrow
	node.add_child(arrow_mi)

	for z_pos in [-cell_size * 0.44, cell_size * 0.44]:
		var roller := MeshInstance3D.new()
		var r_cyl := CylinderMesh.new()
		r_cyl.top_radius = cell_size * 0.06
		r_cyl.bottom_radius = cell_size * 0.06
		r_cyl.height = cell_size * 0.80
		r_cyl.radial_segments = 12
		roller.mesh = r_cyl
		roller.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		roller.position = Vector3(0.0, -cell_size * 0.02, z_pos)
		roller.material_override = mat_steel
		node.add_child(roller)

	for x_side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var r_box := BoxMesh.new()
		r_box.size = Vector3(cell_size * 0.08, cell_size * 0.22, cell_size * 0.95)
		rail.mesh = r_box
		rail.position = Vector3(x_side * (cell_size * 0.42), cell_size * 0.10, 0.0)
		rail.material_override = mat_structure
		node.add_child(rail)
	return node

static func create_sell_zone_visual(cell_size: float, mat_dark_metal: Material) -> Node3D:
	var node := Node3D.new()
	node.name = "SellZoneVisual"

	var body_mi := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(cell_size * 0.90, cell_size * 0.40, cell_size * 0.90)
	body_mi.mesh = b_box
	body_mi.position = Vector3(0.0, -cell_size * 0.25, 0.0)
	var mat_sell := StandardMaterial3D.new()
	mat_sell.albedo_color = Color(0.12, 0.35, 0.22)
	mat_sell.metallic = 0.6
	mat_sell.roughness = 0.35
	body_mi.material_override = mat_sell
	node.add_child(body_mi)

	var funnel_mi := MeshInstance3D.new()
	var f_box := BoxMesh.new()
	f_box.size = Vector3(cell_size * 0.82, cell_size * 0.25, cell_size * 0.82)
	funnel_mi.mesh = f_box
	funnel_mi.position = Vector3(0.0, cell_size * 0.05, 0.0)
	funnel_mi.material_override = mat_dark_metal
	node.add_child(funnel_mi)

	var light_mi := MeshInstance3D.new()
	var l_cyl := CylinderMesh.new()
	l_cyl.top_radius = cell_size * 0.25
	l_cyl.bottom_radius = cell_size * 0.25
	l_cyl.height = cell_size * 0.04
	light_mi.mesh = l_cyl
	light_mi.position = Vector3(0.0, cell_size * 0.18, 0.0)
	var mat_light := StandardMaterial3D.new()
	mat_light.albedo_color = Color(0.2, 0.9, 0.4)
	mat_light.emission_enabled = true
	mat_light.emission = Color(0.25, 0.95, 0.45)
	mat_light.emission_energy_multiplier = 3.0
	light_mi.material_override = mat_light
	node.add_child(light_mi)

	var marker := Marker3D.new()
	marker.name = "AbsorbMarker"
	node.add_child(marker)
	return node

static func create_storage_hopper_visual(cell_size: float, mat_steel: Material, mat_dark_metal: Material) -> Node3D:
	var node := Node3D.new()
	node.name = "StorageHopperVisual"

	var tank_mi := MeshInstance3D.new()
	var t_box := BoxMesh.new()
	t_box.size = Vector3(cell_size * 0.90, cell_size * 0.75, cell_size * 0.90)
	tank_mi.mesh = t_box
	tank_mi.position = Vector3(0.0, -cell_size * 0.05, 0.0)
	var mat_tank := StandardMaterial3D.new()
	mat_tank.albedo_color = Color(0.35, 0.38, 0.42)
	mat_tank.metallic = 0.7
	mat_tank.roughness = 0.4
	tank_mi.material_override = mat_tank
	node.add_child(tank_mi)

	var top_mi := MeshInstance3D.new()
	var tp_box := BoxMesh.new()
	tp_box.size = Vector3(cell_size * 0.80, cell_size * 0.15, cell_size * 0.80)
	top_mi.mesh = tp_box
	top_mi.position = Vector3(0.0, cell_size * 0.38, 0.0)
	top_mi.material_override = mat_dark_metal
	node.add_child(top_mi)

	var drop_marker := Marker3D.new()
	drop_marker.name = "DropMarker"
	drop_marker.position = Vector3(0.0, cell_size * 0.45, 0.0)
	node.add_child(drop_marker)

	var gate_mi := MeshInstance3D.new()
	var g_box := BoxMesh.new()
	g_box.size = Vector3(cell_size * 0.45, cell_size * 0.15, cell_size * 0.25)
	gate_mi.mesh = g_box
	gate_mi.position = Vector3(0.0, -cell_size * 0.28, cell_size * 0.42)
	gate_mi.material_override = mat_steel
	node.add_child(gate_mi)

	var eject_marker := Marker3D.new()
	eject_marker.name = "EjectMarker"
	eject_marker.position = Vector3(0.0, -cell_size * 0.25, cell_size * 0.48)
	node.add_child(eject_marker)
	return node
