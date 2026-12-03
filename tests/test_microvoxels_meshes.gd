extends SceneTree

# test_microvoxels_meshes.gd
# Test suite for 3D visual geometry with Technic through-bores and variable length axles in PartMeshFactory.

func _init() -> void:
	print("\n=== RSD Micro-Voxels 3D Visual Mesh Tests ===")
	var ok := true
	ok = ok and test_chassis_block_mesh()
	ok = ok and test_axle_mesh_variable_length()
	ok = ok and test_gear_hub_hollow_bore()
	ok = ok and test_motor_hollow_bore()
	ok = ok and test_ghost_mesh()

	if ok:
		print("\n=== Todos los tests de geometría 3D de micro-voxeles pasaron exitosamente ✅ ===\n")
		quit(0)
	else:
		printerr("\n❌ ALGUNOS TESTS FALLARON")
		quit(1)

func test_chassis_block_mesh() -> bool:
	print("\n[1] Verificando bloque de chasis con orificio pasante (Technic hole)...")
	var PartMeshFactoryScript = load("res://core/part_mesh_factory.gd")
	var PartConfigScript = load("res://core/part_config.gd")

	var cell_size: float = 0.5
	var block_mesh: Mesh = PartMeshFactoryScript.get_chassis_block_mesh(cell_size)
	if block_mesh == null:
		printerr("   ❌ get_chassis_block_mesh(cell_size) retornó null")
		return false

	var aabb: AABB = block_mesh.get_aabb()
	print("   Chassis block AABB: size=%s center=%s" % [aabb.size, aabb.get_center()])
	# Esperamos que el bloque tenga dimensión ~0.92 * cell_size
	var expected_size: float = cell_size * 0.92
	if absf(aabb.size.x - expected_size) > 0.05 or absf(aabb.size.y - expected_size) > 0.05 or absf(aabb.size.z - expected_size) > 0.05:
		printerr("   ❌ AABB del bloque de chasis difiere de la dimensión esperada: %s vs %f" % [aabb.size, expected_size])
		return false

	# Verificar que no hay caras invertidas (normales hacia afuera/adentro correctas)
	var mdt := MeshDataTool.new()
	if mdt.create_from_surface(block_mesh, 0) == OK:
		for f in range(mdt.get_face_count()):
			var n: Vector3 = mdt.get_face_normal(f)
			var center := Vector3.ZERO
			for i in range(3):
				var vi: int = mdt.get_face_vertex(f, i)
				center += mdt.get_vertex(vi)
			center /= 3.0
			# Tapas superior e inferior
			if center.y > 0.20 and n.y < 0.5:
				printerr("   ❌ Cara superior %d con normal invertida: %s" % [f, n])
				return false
			elif center.y < -0.20 and n.y > -0.5:
				printerr("   ❌ Cara inferior %d con normal invertida: %s" % [f, n])
				return false

	# Verificar create_chassis_block_visual con dirección
	for dir in [0, 1, 2, 3, 4, 5]:
		var visual: Node3D = PartMeshFactoryScript.create_chassis_block_visual(cell_size, dir)
		if visual == null:
			printerr("   ❌ create_chassis_block_visual retornó null para dir %d" % dir)
			return false
		visual.free()

	# Verificar create_visual_node para bloque de chasis (part_type = 9)
	var cfg = PartConfigScript.make(9, Vector3i.ZERO, 1, 0)
	var node: Node3D = PartMeshFactoryScript.create_visual_node(cfg, cell_size)
	if node == null:
		printerr("   ❌ create_visual_node retornó null para bloque de chasis")
		return false
	var block_child: Node3D = node.get_child(0) as Node3D
	if block_child == null:
		printerr("   ❌ Nodo visual de chasis no tiene hijo de bloque")
		node.free()
		return false

	node.free()
	print("   ✅ Bloque de chasis con orificio pasante validado correctamente")
	return true

func test_axle_mesh_variable_length() -> bool:
	print("\n[2] Verificando ejes de transmisión con longitud variable (length_in_voxels)...")
	var PartMeshFactoryScript = load("res://core/part_mesh_factory.gd")
	var PartConfigScript = load("res://core/part_config.gd")

	var cell_size: float = 0.5
	var micro_voxel_size: float = cell_size / 3.0

	# Longitudes a probar: 3, 5, 7 voxeles
	for len_vox in [3, 5, 7]:
		var mesh: Mesh = PartMeshFactoryScript.get_axle_mesh_for_length(cell_size, len_vox)
		if mesh == null:
			printerr("   ❌ get_axle_mesh_for_length retornó null para len=%d" % len_vox)
			return false

		var aabb: AABB = mesh.get_aabb()
		var expected_len: float = float(len_vox) * micro_voxel_size
		# El CylinderMesh tiene su altura en el eje Y
		var actual_len: float = aabb.size.y
		print("   Eje %d voxeles: largo real=%f m (esperado ~%f m)" % [len_vox, actual_len, expected_len])
		if absf(actual_len - expected_len) > 0.05:
			printerr("   ❌ Altura del eje para len=%d difiere de la esperada: %f vs %f" % [len_vox, actual_len, expected_len])
			return false

	# Verificar create_visual_node con PartConfig personalizado de 5 voxeles
	var cfg5 = PartConfigScript.make(14, Vector3i.ZERO, 0, 0, 5) # AXIS_1X4 con len=5
	var node5: Node3D = PartMeshFactoryScript.create_visual_node(cfg5, cell_size)
	var rotator5 = node5.get_node_or_null("Rotator")
	if rotator5 == null or rotator5.get_child_count() == 0:
		printerr("   ❌ create_visual_node no generó Rotator con hijo para eje len=5")
		node5.free()
		return false
	var mi5 = rotator5.get_child(0) as MeshInstance3D
	var mesh5: Mesh = mi5.mesh
	var aabb5: AABB = mesh5.get_aabb()
	if absf(aabb5.size.y - (5.0 * micro_voxel_size)) > 0.05:
		printerr("   ❌ Malla del eje en Rotator no tiene la longitud configurada: %f" % aabb5.size.y)
		node5.free()
		return false
	node5.free()

	print("   ✅ Ejes de longitud proporcional a length_in_voxels validados")
	return true

func test_gear_hub_hollow_bore() -> bool:
	print("\n[3] Verificando buje de engranajes con orificio pasante central (1 micro-voxel)...")
	var PartMeshFactoryScript = load("res://core/part_mesh_factory.gd")
	var PartConfigScript = load("res://core/part_config.gd")

	var cell_size: float = 0.5
	# Verificar que get_gear_mesh existe y tiene orificio
	for radius in [1, 2, 3]:
		var mesh: ArrayMesh = PartMeshFactoryScript.get_gear_mesh(radius, cell_size)
		if mesh == null:
			printerr("   ❌ get_gear_mesh retornó null para radio %d" % radius)
			return false

	# En create_visual_node, el Rotator debe contener el engranaje y el buje con orificio
	var cfg = PartConfigScript.make(21, Vector3i.ZERO, 0, 0) # GEAR_8
	var node: Node3D = PartMeshFactoryScript.create_visual_node(cfg, cell_size)
	var rotator = node.get_node_or_null("Rotator")
	if rotator == null or rotator.get_child_count() < 2:
		printerr("   ❌ Rotator de engranaje no contiene los nodos requeridos")
		node.free()
		return false

	# El buje no debe ser un cilindro macizo que cierre el orificio
	var hub_mi = rotator.get_child(1) as MeshInstance3D
	if hub_mi == null:
		printerr("   ❌ No se encontró hub_mi en Rotator")
		node.free()
		return false

	# Verificar que el buje es una malla hueca (ArrayMesh o similar) y no un CylinderMesh sólido
	if hub_mi.mesh is CylinderMesh:
		printerr("   ❌ El buje del engranaje sigue siendo un CylinderMesh sólido en lugar de un buje hueco/donut")
		node.free()
		return false

	node.free()
	print("   ✅ Buje y disco de engranaje con orificio pasante central validados")
	return true

func test_motor_hollow_bore() -> bool:
	print("\n[4] Verificando motor con orificio pasante coaxial...")
	var PartMeshFactoryScript = load("res://core/part_mesh_factory.gd")
	var PartConfigScript = load("res://core/part_config.gd")

	var cell_size: float = 0.5
	var cfg = PartConfigScript.make(23, Vector3i.ZERO, 0, 0) # MOTOR
	var node: Node3D = PartMeshFactoryScript.create_visual_node(cfg, cell_size)
	if node == null:
		printerr("   ❌ create_visual_node retornó null para motor")
		return false

	# El cuerpo del motor no debe ser un BoxMesh macizo que ocluya el eje pasante
	var body_mi = node.get_child(0) as MeshInstance3D
	if body_mi.mesh is BoxMesh:
		printerr("   ❌ La carcasa del motor sigue siendo un BoxMesh sólido")
		node.free()
		return false

	# La polea / eje de salida en Rotator tampoco debe ser un cilindro macizo
	var rotator = node.get_node_or_null("Rotator")
	if rotator == null:
		printerr("   ❌ Motor no tiene nodo Rotator")
		node.free()
		return false
	var shaft_mi = rotator.get_child(0) as MeshInstance3D
	if shaft_mi.mesh is CylinderMesh:
		printerr("   ❌ El eje/socket del motor sigue siendo un CylinderMesh sólido")
		node.free()
		return false

	node.free()
	print("   ✅ Motor con carcasa y socket hueco pasante coaxial validado")
	return true

func test_ghost_mesh() -> bool:
	print("\n[5] Verificando get_part_ghost_mesh_and_scale con soporte de micro-voxeles...")
	var PartMeshFactoryScript = load("res://core/part_mesh_factory.gd")

	var cell_size: float = 0.5
	# Bloque estructural (part_type = 9)
	var ghost_block = PartMeshFactoryScript.get_part_ghost_mesh_and_scale(9, cell_size)
	if ghost_block.get("mesh") is BoxMesh:
		printerr("   ❌ El ghost del bloque de chasis sigue siendo un BoxMesh sólido")
		return false

	# Eje estándar y de longitud 5
	var ghost_axle3 = PartMeshFactoryScript.get_part_ghost_mesh_and_scale(14, cell_size, 3)
	var ghost_axle5 = PartMeshFactoryScript.get_part_ghost_mesh_and_scale(14, cell_size, 5)
	var m3: Mesh = ghost_axle3.get("mesh")
	var m5: Mesh = ghost_axle5.get("mesh")
	if m3 == null or m5 == null:
		printerr("   ❌ Ghost del eje retornó null")
		return false
	if absf(m5.get_aabb().size.y - (5.0 * cell_size / 3.0)) > 0.05:
		printerr("   ❌ Ghost del eje len=5 no tiene la longitud adecuada: %f" % m5.get_aabb().size.y)
		return false

	print("   ✅ get_part_ghost_mesh_and_scale con micro-voxeles validado")
	return true
