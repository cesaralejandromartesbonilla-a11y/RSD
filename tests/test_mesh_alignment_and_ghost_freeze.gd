## test_mesh_alignment_and_ghost_freeze.gd
## Test suite para validar la alineación geométrica 3D de mallas (túnel Technic coaxial, socket de motor),
## congelamiento del Ghost durante la rotación [R] y rueda radial ampliada con centro translúcido.

extends SceneTree

const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartData = preload("res://core/part_data.gd")
const PartEnums = preload("res://core/part_enums.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const BuildModeScript = preload("res://building/build_mode.gd")
const RadialMenuScript = preload("res://ui/radial_orientation_menu.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Alineación de Mallas 3D, Ghost Fijo y Rueda Radial Ampliada ===")

	_test_chassis_block_tunnel_alignment()
	_test_chassis_beam_length_and_tunnel_alignment()
	_test_motor_shaft_and_mounting_alignment()
	_test_radial_menu_dimensions_and_center_visibility()
	_test_build_mode_ghost_freeze_during_rotation()

	print("\n=== Todos los tests de alineación y previsualización fija pasaron con éxito (100%) ✅ ===\n")
	quit(0)

func _test_chassis_block_tunnel_alignment() -> void:
	print("\n[1] Verificando alineación del túnel de bloque de chasis a lo largo de fwd...")
	var cell_size: float = 0.50
	var block_cfg := PartConfig.make(1, Vector3i.ZERO, PartEnums.PartDirection.NORTH, 0, 3)
	var node: Node3D = PartMeshFactory.create_visual_node(block_cfg, cell_size)
	assert(node != null, "El nodo visual no debe ser nulo")

	# En NORTH (+Z), fwd es (0, 0, 1), up es (0, 1, 0), right es (1, 0, 0)
	# La base del nodo visual debe mapear el eje local Z a fwd (+Z)
	var basis: Basis = node.basis
	assert(basis.z.is_equal_approx(Vector3(0, 0, 1)), "El eje local Z debe coincidir con fwd (0, 0, 1)")
	assert(basis.y.is_equal_approx(Vector3(0, 1, 0)), "El eje local Y debe coincidir con up (0, 1, 0)")
	assert(basis.x.is_equal_approx(Vector3(1, 0, 0)), "El eje local X debe coincidir con right (1, 0, 0)")

	# Comprobar que en EAST (+X), el túnel (Z local) rota hacia +X
	var east_cfg := PartConfig.make(1, Vector3i.ZERO, PartEnums.PartDirection.EAST, 0, 3)
	var east_node: Node3D = PartMeshFactory.create_visual_node(east_cfg, cell_size)
	assert(east_node.basis.z.is_equal_approx(Vector3(1, 0, 0)), "En EAST, el túnel debe apuntar hacia +X")

	node.free()
	east_node.free()
	print("   ✅ Túnel pasante de bloque de chasis alineado coaxialmente con fwd")

func _test_chassis_beam_length_and_tunnel_alignment() -> void:
	print("\n[2] Verificando viga de chasis extensible a lo largo del eje Z (fwd)...")
	var cell_size: float = 0.50
	var beam_mesh: ArrayMesh = PartMeshFactory.get_chassis_beam_mesh(cell_size, 9)
	assert(beam_mesh != null, "La malla de viga no debe ser nula")

	var aabb: AABB = beam_mesh.get_aabb()
	# Longitud en Z debe ser 3x la de X/Y (9 micro-voxeles vs 3 micro-voxeles)
	assert(aabb.size.z > aabb.size.x * 2.5, "La longitud extensible de la viga debe estar a lo largo del eje Z")
	print("   ✅ Viga de chasis extensible verificada con dimensión longitudinal en Z (fwd)")

func _test_motor_shaft_and_mounting_alignment() -> void:
	print("\n[3] Verificando alineación de socket de salida y anclajes del motor...")
	var cell_size: float = 0.50
	var motor_cfg := PartConfig.make(58, Vector3i.ZERO, PartEnums.PartDirection.NORTH, 0, 3)
	var node: Node3D = PartMeshFactory.create_visual_node(motor_cfg, cell_size)

	# Buscar el hijo Rotator y su shaft
	var rotator: Node3D = node.get_node_or_null("Rotator") as Node3D
	assert(rotator != null, "El motor debe tener un nodo Rotator")
	var shaft: MeshInstance3D = rotator.get_child(0) as MeshInstance3D
	assert(shaft != null, "El rotator debe contener el socket del eje")

	# El socket de salida debe estar ubicado en +Z (frontal, a lo largo de fwd)
	assert(shaft.position.z > 0.20, "El socket de salida del motor debe estar en la cara frontal (+Z)")
	assert(absf(shaft.position.y) < 0.05, "El socket de salida no debe estar desplazado en Y")

	node.free()
	print("   ✅ Socket de motor en cara frontal (+Z) coaxial con el eje de transmisión")

func _test_radial_menu_dimensions_and_center_visibility() -> void:
	print("\n[4] Verificando dimensiones ampliadas y hueco central despejado del menú radial...")
	var menu := RadialMenuScript.new()
	assert(menu.outer_radius >= 180.0, "outer_radius debe ser >= 180px para visualización cómoda")
	assert(menu.inner_radius >= 75.0, "inner_radius debe ser >= 75px para dejar ver el bloque central")
	assert(menu.center_radius >= 65.0, "center_radius debe ser >= 65px")
	menu.free()
	print("   ✅ Dimensiones ampliadas de rueda radial (outer=190, inner=80, center=70) validadas")

func _test_build_mode_ghost_freeze_during_rotation() -> void:
	print("\n[5] Verificando congelamiento del ghost durante la rotación referencial [R]...")
	var bm := BuildModeScript.new()
	bm._build_ghost_mats()
	bm._create_ghost()
	# Simular estado de ghost
	bm._ghost_grid_pos = Vector3i(6, 0, 9)
	bm._enter_rotation_mode()
	assert(bm._r_held == true, "_r_held debe ser true al entrar en modo rotación")
	assert(bm._frozen_ghost_grid_pos == Vector3i(6, 0, 9), "_frozen_ghost_grid_pos debe almacenar la posición actual")

	# Simular llamada a _update_ghost mientras _r_held está activo
	bm.selected_part_type = 1
	bm._update_ghost()
	assert(bm._ghost_grid_pos == Vector3i(6, 0, 9), "El ghost no debe moverse de _frozen_ghost_grid_pos mientras _r_held == true")
	assert(bm._ghost.position.is_equal_approx(Vector3(6, 0, 9) * bm.micro_cell_size), "La posición 3D del ghost debe mantenerse congelada")

	bm.free()
	print("   ✅ Ghost congelado en el sitio durante la selección radial validado")
