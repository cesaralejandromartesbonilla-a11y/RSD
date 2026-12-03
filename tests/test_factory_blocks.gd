## test_factory_blocks.gd
## Test suite para los bloques constructibles de factoría en RSD (Extractor y Cinta).

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartRegistry = preload("res://core/part_registry.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const PartConfig = preload("res://core/part_config.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")
const BlockExtractorController = preload("res://factory/machines/block_extractor_controller.gd")
const BlockConveyorController = preload("res://factory/logistics/block_conveyor_controller.gd")
const PickableItem = preload("res://factory/items/pickable_item.gd")
const BuildMode = preload("res://building/build_mode.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Bloques Constructibles de Factoría (Extractor y Cinta) ===")

	_test_part_data_and_registry()
	_test_mesh_factory_visuals_and_ghosts()
	_test_runtime_controllers_and_spawner()
	_test_build_mode_hotbar_integration()

	print("\n=== Todos los tests de Bloques de Factoría pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_part_data_and_registry() -> void:
	print("\n[1] Verificando PartData y PartRegistry para Extractor (360) y Cinta (361)...")
	var extractor_id: int = PartEnums.PartType.PART_EXTRACTOR_DRILL
	var conveyor_id: int = PartEnums.PartType.PART_CONVEYOR_BELT

	assert(extractor_id == 360, "ID de PART_EXTRACTOR_DRILL debe ser 360")
	assert(conveyor_id == 361, "ID de PART_CONVEYOR_BELT debe ser 361")

	# PartData
	assert(PartData.is_extractor(extractor_id), "PartData.is_extractor debe retornar true para 360")
	assert(!PartData.is_extractor(conveyor_id), "PartData.is_extractor debe retornar false para 361")
	assert(PartData.is_conveyor(conveyor_id), "PartData.is_conveyor debe retornar true para 361")
	assert(!PartData.is_conveyor(extractor_id), "PartData.is_conveyor debe retornar false para 360")

	assert(!PartData.is_extensible(extractor_id), "Extractor no debe ser extensible con cincel")
	assert(!PartData.is_extensible(conveyor_id), "Cinta no debe ser extensible con cincel")

	assert(PartData.get_part_name(extractor_id) == "Extractor Minero", "Nombre de extractor incorrecto")
	assert(PartData.get_part_name(conveyor_id) == "Cinta Transportadora", "Nombre de cinta incorrecto")

	# PartRegistry
	var reg: Node = PartRegistry.new()
	reg._register_mvp_parts()
	var ext_entry = reg.get_entry(extractor_id)
	assert(ext_entry != null, "Extractor debe estar registrado en el catálogo")
	assert(ext_entry.unlocked, "Extractor debe estar desbloqueado")
	assert(ext_entry.category == 5, "Extractor debe pertenecer a la categoría FACTORIES (5)")

	var conv_entry = reg.get_entry(conveyor_id)
	assert(conv_entry != null, "Cinta debe estar registrada en el catálogo")
	assert(conv_entry.unlocked, "Cinta debe estar desbloqueada")
	assert(conv_entry.category == 5, "Cinta debe pertenecer a la categoría FACTORIES (5)")

	reg.free()
	print("   ✅ Enumeraciones, metadatos físicos y registro en catálogo validados")

func _test_mesh_factory_visuals_and_ghosts() -> void:
	print("\n[2] Verificando creación de nodos visuales 3D y previsualización fantasma...")
	var extractor_id: int = PartEnums.PartType.PART_EXTRACTOR_DRILL
	var conveyor_id: int = PartEnums.PartType.PART_CONVEYOR_BELT

	# Nodos visuales
	var ext_cfg := PartConfig.make(extractor_id, Vector3i(0, 0, 0), 0, 0)
	var ext_visual: Node3D = PartMeshFactory.create_visual_node(ext_cfg, 0.5)
	assert(ext_visual != null, "create_visual_node debe devolver Node3D para extractor")
	var rotator = ext_visual.find_child("Rotator", true, false)
	assert(rotator != null, "Extractor debe tener nodo 'Rotator' para la broca")
	var spawn_marker = ext_visual.find_child("SpawnMarker", true, false)
	assert(spawn_marker != null, "Extractor debe tener nodo 'SpawnMarker' para eyección")

	var conv_cfg := PartConfig.make(conveyor_id, Vector3i(0, 0, 1), 0, 0)
	var conv_visual: Node3D = PartMeshFactory.create_visual_node(conv_cfg, 0.5)
	assert(conv_visual != null, "create_visual_node debe devolver Node3D para cinta")
	var surface_node = conv_visual.find_child("BeltSurface", true, false)
	assert(surface_node != null, "Cinta debe tener nodo 'BeltSurface'")

	# Mallas ghost
	var ghost_ext = PartMeshFactory.get_part_ghost_mesh_and_scale(extractor_id, 0.5)
	assert(ghost_ext.mesh != null, "Ghost mesh de extractor no debe ser nula")
	var ghost_conv = PartMeshFactory.get_part_ghost_mesh_and_scale(conveyor_id, 0.5)
	assert(ghost_conv.mesh != null, "Ghost mesh de cinta no debe ser nula")

	ext_visual.free()
	conv_visual.free()
	print("   ✅ Geometría 3D, jerarquías de nodos internos y mallas ghost verificadas")

func _test_runtime_controllers_and_spawner() -> void:
	print("\n[3] Verificando controladores de runtime y ensamblado en vehículo físico...")
	var root_node := Node3D.new()
	root_node.name = "TestWorld"
	root.add_child(root_node)

	var chassis := RigidBody3D.new()
	chassis.name = "TestChassis"
	root_node.add_child(chassis)

	var extractor_id: int = PartEnums.PartType.PART_EXTRACTOR_DRILL
	var conveyor_id: int = PartEnums.PartType.PART_CONVEYOR_BELT

	# Instanciar visuales
	var ext_cfg := PartConfig.make(extractor_id, Vector3i(0, 0, 0), 0, 0)
	var ext_visual: Node3D = PartMeshFactory.create_visual_node(ext_cfg, 0.5)
	ext_visual.position = Vector3(0, 0, 0)
	chassis.add_child(ext_visual)

	var conv_cfg := PartConfig.make(conveyor_id, Vector3i(0, 0, 1), 0, 0)
	var conv_visual: Node3D = PartMeshFactory.create_visual_node(conv_cfg, 0.5)
	conv_visual.position = Vector3(0, 0, 1.0)
	chassis.add_child(conv_visual)

	# Controladores
	var ext_ctrl := BlockExtractorController.new()
	ext_ctrl.setup(ext_visual, 0.5)
	chassis.add_child(ext_ctrl)

	var conv_ctrl := BlockConveyorController.new()
	conv_ctrl.setup(conv_visual, 0.5)
	chassis.add_child(conv_ctrl)

	# Probar extracción forzada
	var item: PickableItem = ext_ctrl.extract_ore()
	assert(item != null, "extract_ore debe generar un PickableItem")
	assert(item.data != null, "PickableItem debe poseer data ItemData asignado")
	assert(item.data.id == &"iron_ore", "ItemData debe ser 'iron_ore'")
	assert(item.linear_velocity.length() > 0.1, "El ítem debe eyectarse con impulso físico")

	# Probar transporte de cinta
	assert(conv_ctrl.collision_layer != 0, "Cinta debe tener collision_layer configurado")
	assert(conv_ctrl.collision_mask != 0, "Cinta debe detectar collision_mask")

	# Simular detección en la cinta
	conv_ctrl._on_body_entered(item)
	assert(conv_ctrl._tracked_bodies.has(item), "Cinta debe trackear el cuerpo al entrar en su área")

	# Simular física de transporte
	var initial_vz: float = item.linear_velocity.z
	conv_ctrl._physics_process(0.016)
	assert(item.linear_velocity.z >= initial_vz, "Cinta debe propulsar el ítem a lo largo de su eje Z frontal")

	conv_ctrl._on_body_exited(item)
	assert(!conv_ctrl._tracked_bodies.has(item), "Cinta debe dejar de trackear el cuerpo al salir")

	item.free()
	root_node.queue_free()
	print("   ✅ Controladores funcionales verificados: broca, eyección parabólica y empuje en cinta")

func _test_build_mode_hotbar_integration() -> void:
	print("\n[4] Verificando integración en Hotbar de BuildMode...")
	assert(BuildMode.HOTBAR_PARTS.size() == 10, "HOTBAR_PARTS debe contener exactamente 10 slots (1..0)")
	assert(BuildMode.HOTBAR_PARTS[8] == 360, "Slot [9] debe ser PART_EXTRACTOR_DRILL (360)")
	assert(BuildMode.HOTBAR_PARTS[9] == 361, "Slot [0] debe ser PART_CONVEYOR_BELT (361)")
	print("   ✅ Mapeo numérico de slots [9] y [0] en BuildMode 100% verificado")
