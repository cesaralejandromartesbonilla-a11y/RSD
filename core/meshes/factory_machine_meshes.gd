## factory_machine_meshes.gd
## Mallas procedurales para máquinas de procesamiento (extractor, horno y prensa).

class_name FactoryMachineMeshes
extends RefCounted

static func create_extractor_drill_visual(cell_size: float, mat_steel: Material, mat_dark_metal: Material, mat_hole: Material) -> Node3D:
	var node := Node3D.new()
	node.name = "ExtractorVisual"

	var body_mi := MeshInstance3D.new()
	var b_mesh := BoxMesh.new()
	b_mesh.size = Vector3(cell_size * 0.90, cell_size * 0.90, cell_size * 0.65)
	body_mi.mesh = b_mesh
	body_mi.position = Vector3(0.0, 0.0, -cell_size * 0.12)
	var mat_ext := StandardMaterial3D.new()
	mat_ext.albedo_color = Color(0.88, 0.62, 0.12)
	mat_ext.metallic = 0.65
	mat_ext.roughness = 0.38
	body_mi.material_override = mat_ext
	node.add_child(body_mi)

	var rotator := Node3D.new()
	rotator.name = "Rotator"
	rotator.position = Vector3(0.0, 0.0, cell_size * 0.22)
	node.add_child(rotator)

	var drill_mi := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.01
	cone.bottom_radius = cell_size * 0.32
	cone.height = cell_size * 0.45
	cone.radial_segments = 12
	drill_mi.mesh = cone
	drill_mi.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	drill_mi.position = Vector3(0.0, 0.0, cell_size * 0.20)
	drill_mi.material_override = mat_steel
	rotator.add_child(drill_mi)

	for angle in [0.0, 90.0, 180.0, 270.0]:
		var fin := MeshInstance3D.new()
		var fin_box := BoxMesh.new()
		fin_box.size = Vector3(cell_size * 0.03, cell_size * 0.08, cell_size * 0.35)
		fin.mesh = fin_box
		fin.rotation = Vector3(0.0, 0.0, deg_to_rad(angle))
		fin.position = Vector3(0.0, 0.0, cell_size * 0.15)
		fin.material_override = mat_dark_metal
		rotator.add_child(fin)

	var chute_mi := MeshInstance3D.new()
	var chute_box := BoxMesh.new()
	chute_box.size = Vector3(cell_size * 0.42, cell_size * 0.35, cell_size * 0.42)
	chute_mi.mesh = chute_box
	chute_mi.rotation = Vector3(deg_to_rad(-25.0), 0.0, 0.0)
	chute_mi.position = Vector3(0.0, cell_size * 0.32, -cell_size * 0.28)
	chute_mi.material_override = mat_dark_metal
	node.add_child(chute_mi)

	var hole_mi := MeshInstance3D.new()
	var hole_box := BoxMesh.new()
	hole_box.size = Vector3(cell_size * 0.32, cell_size * 0.05, cell_size * 0.32)
	hole_mi.mesh = hole_box
	hole_mi.position = Vector3(0.0, cell_size * 0.45, -cell_size * 0.35)
	hole_mi.material_override = mat_hole
	node.add_child(hole_mi)

	var spawn_marker := Marker3D.new()
	spawn_marker.name = "SpawnMarker"
	spawn_marker.position = Vector3(0.0, cell_size * 0.50, -cell_size * 0.45)
	node.add_child(spawn_marker)
	return node

static func create_furnace_visual(cell_size: float, mat_steel: Material, mat_dark_metal: Material, mat_hole: Material) -> Node3D:
	var node := Node3D.new()
	node.name = "FurnaceVisual"

	var body_mi := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(cell_size * 0.90, cell_size * 1.95, cell_size * 0.90)
	body_mi.mesh = b_box
	body_mi.position = Vector3(0.0, cell_size * 0.50, 0.0)
	var mat_furnace := StandardMaterial3D.new()
	mat_furnace.albedo_color = Color(0.24, 0.20, 0.18)
	mat_furnace.roughness = 0.85
	body_mi.material_override = mat_furnace
	node.add_child(body_mi)

	var chimney_mi := MeshInstance3D.new()
	var c_cyl := CylinderMesh.new()
	c_cyl.top_radius = cell_size * 0.14
	c_cyl.bottom_radius = cell_size * 0.18
	c_cyl.height = cell_size * 0.45
	c_cyl.radial_segments = 12
	chimney_mi.mesh = c_cyl
	chimney_mi.position = Vector3(0.0, cell_size * 1.65, 0.0)
	chimney_mi.material_override = mat_dark_metal
	node.add_child(chimney_mi)

	var fire_mi := MeshInstance3D.new()
	var f_box := BoxMesh.new()
	f_box.size = Vector3(cell_size * 0.45, cell_size * 0.35, cell_size * 0.04)
	fire_mi.mesh = f_box
	fire_mi.position = Vector3(0.0, cell_size * 0.75, cell_size * 0.46)
	var mat_fire := StandardMaterial3D.new()
	mat_fire.albedo_color = Color(1.0, 0.45, 0.08)
	mat_fire.emission_enabled = true
	mat_fire.emission = Color(1.0, 0.38, 0.05)
	mat_fire.emission_energy_multiplier = 2.8
	fire_mi.material_override = mat_fire
	node.add_child(fire_mi)

	_add_tunnel_io(node, cell_size, mat_steel, mat_hole)
	return node

static func create_press_visual(cell_size: float, mat_steel: Material, mat_dark_metal: Material, mat_hole: Material) -> Node3D:
	var node := Node3D.new()
	node.name = "PressVisual"

	var mat_frame := StandardMaterial3D.new()
	mat_frame.albedo_color = Color(0.20, 0.35, 0.55)
	mat_frame.metallic = 0.5
	mat_frame.roughness = 0.4

	for x_side in [-1.0, 1.0]:
		var col_mi := MeshInstance3D.new()
		var col_box := BoxMesh.new()
		col_box.size = Vector3(cell_size * 0.18, cell_size * 1.95, cell_size * 0.65)
		col_mi.mesh = col_box
		col_mi.position = Vector3(x_side * (cell_size * 0.36), cell_size * 0.50, 0.0)
		col_mi.material_override = mat_frame
		node.add_child(col_mi)

	var beam_mi := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(cell_size * 0.90, cell_size * 0.28, cell_size * 0.68)
	beam_mi.mesh = b_box
	beam_mi.position = Vector3(0.0, cell_size * 1.35, 0.0)
	beam_mi.material_override = mat_frame
	node.add_child(beam_mi)

	var cyl_mi := MeshInstance3D.new()
	var cy_mesh := CylinderMesh.new()
	cy_mesh.top_radius = cell_size * 0.18
	cy_mesh.bottom_radius = cell_size * 0.18
	cy_mesh.height = cell_size * 0.45
	cyl_mi.mesh = cy_mesh
	cyl_mi.position = Vector3(0.0, cell_size * 1.10, 0.0)
	cyl_mi.material_override = mat_dark_metal
	node.add_child(cyl_mi)

	var anvil_mi := MeshInstance3D.new()
	var a_box := BoxMesh.new()
	a_box.size = Vector3(cell_size * 0.88, cell_size * 0.15, cell_size * 0.88)
	anvil_mi.mesh = a_box
	anvil_mi.position = Vector3(0.0, -cell_size * 0.15, 0.0)
	anvil_mi.material_override = mat_dark_metal
	node.add_child(anvil_mi)

	var piston := Node3D.new()
	piston.name = "Piston"
	piston.position = Vector3(0.0, cell_size * 0.70, 0.0)
	node.add_child(piston)

	var shaft_mi := MeshInstance3D.new()
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = cell_size * 0.10
	s_cyl.bottom_radius = cell_size * 0.10
	s_cyl.height = cell_size * 0.75
	s_cyl.radial_segments = 12
	shaft_mi.mesh = s_cyl
	shaft_mi.position = Vector3(0.0, cell_size * 0.30, 0.0)
	shaft_mi.material_override = mat_steel
	piston.add_child(shaft_mi)

	var head_mi := MeshInstance3D.new()
	var h_box := BoxMesh.new()
	h_box.size = Vector3(cell_size * 0.50, cell_size * 0.12, cell_size * 0.50)
	head_mi.mesh = h_box
	head_mi.material_override = mat_dark_metal
	piston.add_child(head_mi)

	_add_tunnel_io(node, cell_size, mat_steel, mat_hole)
	return node

static func _add_tunnel_io(node: Node3D, cell_size: float, mat_steel: Material, mat_hole: Material) -> void:
	for z_sign in [-1.0, 1.0]:
		var tun := MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(cell_size * 0.55, cell_size * 0.38, cell_size * 0.15)
		tun.mesh = tbox
		tun.position = Vector3(0.0, 0.08, z_sign * cell_size * 0.44)
		tun.material_override = mat_hole
		node.add_child(tun)

	var drop_marker := Marker3D.new()
	drop_marker.name = "DropMarker"
	drop_marker.position = Vector3(0.0, 0.0, -cell_size * 0.35)
	node.add_child(drop_marker)

	var ramp_mi := MeshInstance3D.new()
	var r_box := BoxMesh.new()
	r_box.size = Vector3(cell_size * 0.48, cell_size * 0.04, cell_size * 0.22)
	ramp_mi.mesh = r_box
	ramp_mi.position = Vector3(0.0, -0.01, cell_size * 0.44)
	ramp_mi.material_override = mat_steel
	node.add_child(ramp_mi)

	var eject_marker := Marker3D.new()
	eject_marker.name = "EjectMarker"
	eject_marker.position = Vector3(0.0, 0.0, cell_size * 0.45)
	node.add_child(eject_marker)
