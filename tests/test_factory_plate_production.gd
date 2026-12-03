## test_factory_plate_production.gd
## Test suite para la producción completa de planchas en factorías RSD (Extractor -> Horno -> Prensa).

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartRegistry = preload("res://core/part_registry.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const PartConfig = preload("res://core/part_config.gd")
const FactoryItemRegistry = preload("res://factory/resources/factory_item_registry.gd")
const BlockExtractorController = preload("res://factory/machines/block_extractor_controller.gd")
const BlockConveyorController = preload("res://factory/logistics/block_conveyor_controller.gd")
const BlockFurnaceController = preload("res://factory/machines/block_furnace_controller.gd")
const BlockPressController = preload("res://factory/machines/block_press_controller.gd")
const PickableItem = preload("res://factory/items/pickable_item.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Producción Completa de Planchas (Etapa 6 - Factorías) ===")

	_test_part_data_and_registry()
	_test_visual_nodes_and_components()
	_test_factory_registry_and_recipes()
	_test_end_to_end_plate_production_pipeline()

	print("\n=== Todos los tests de Producción de Planchas pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_part_data_and_registry() -> void:
	print("\n[1] Verificando PartData y PartRegistry para Horno (362) y Prensa (363)...")
	var furnace_id: int = PartEnums.PartType.PART_FURNACE
	var press_id: int = PartEnums.PartType.PART_PRESS

	assert(furnace_id == 362, "ID de PART_FURNACE debe ser 362")
	assert(press_id == 363, "ID de PART_PRESS debe ser 363")

	assert(PartData.is_furnace(furnace_id), "PartData.is_furnace debe retornar true para 362")
	assert(!PartData.is_furnace(press_id), "PartData.is_furnace debe retornar false para 363")
	assert(PartData.is_press(press_id), "PartData.is_press debe retornar true para 363")
	assert(!PartData.is_press(furnace_id), "PartData.is_press debe retornar false para 362")

	assert(!PartData.is_extensible(furnace_id), "Horno no debe ser extensible con cincel")
	assert(!PartData.is_extensible(press_id), "Prensa no debe ser extensible con cincel")

	assert(PartData.get_part_name(furnace_id) == "Horno de Fundición", "Nombre de horno incorrecto")
	assert(PartData.get_part_name(press_id) == "Prensa Mecánica", "Nombre de prensa incorrecto")

	var reg: Node = PartRegistry.new()
	reg._register_mvp_parts()
	var furn_entry = reg.get_entry(furnace_id)
	assert(furn_entry != null and furn_entry.unlocked and furn_entry.category == 5, "Horno registrado correctamente en categoría FACTORIES (5)")
	var press_entry = reg.get_entry(press_id)
	assert(press_entry != null and press_entry.unlocked and press_entry.category == 5, "Prensa registrada correctamente en categoría FACTORIES (5)")
	reg.free()
	print("   ✅ Metadatos, protecciones y catálogo validados")

func _test_visual_nodes_and_components() -> void:
	print("\n[2] Verificando geometría 3D, nodos y animación de pistón...")
	var furnace_cfg := PartConfig.make(PartEnums.PartType.PART_FURNACE, Vector3i(0, 0, 0), 0, 0)
	var furnace_vis: Node3D = PartMeshFactory.create_visual_node(furnace_cfg, 0.5)
	assert(furnace_vis != null, "Visual de horno creado")
	assert(furnace_vis.find_child("DropMarker", true, false) != null, "Horno debe tener DropMarker")
	assert(furnace_vis.find_child("EjectMarker", true, false) != null, "Horno debe tener EjectMarker")

	var press_cfg := PartConfig.make(PartEnums.PartType.PART_PRESS, Vector3i(0, 0, 1), 0, 0)
	var press_vis: Node3D = PartMeshFactory.create_visual_node(press_cfg, 0.5)
	assert(press_vis != null, "Visual de prensa creado")
	var piston = press_vis.find_child("Piston", true, false)
	assert(piston != null, "Prensa debe tener nodo animable 'Piston'")
	assert(press_vis.find_child("DropMarker", true, false) != null, "Prensa debe tener DropMarker")
	assert(press_vis.find_child("EjectMarker", true, false) != null, "Prensa debe tener EjectMarker")

	furnace_vis.free()
	press_vis.free()
	print("   ✅ Jerarquías visuales y marcadores de orientación verificados")

func _test_factory_registry_and_recipes() -> void:
	print("\n[3] Verificando recetas en FactoryItemRegistry...")
	var ore = FactoryItemRegistry.get_item(&"iron_ore")
	var ingot = FactoryItemRegistry.get_item(&"iron_ingot")
	var plate = FactoryItemRegistry.get_item(&"reinforced_plate")

	assert(ore.id == &"iron_ore" and ore.item_category == "raw", "Mena válida")
	assert(ingot.id == &"iron_ingot" and ingot.item_category == "refined", "Lingote válido")
	assert(plate.id == &"reinforced_plate" and plate.item_category == "component", "Plancha válida")

	var smelt = FactoryItemRegistry.get_recipe(&"smelt_iron")
	assert(smelt.required_items.size() == 1 and smelt.required_items[0].id == &"iron_ore", "Fundición requiere 1 mena")
	assert(smelt.result_item.id == &"iron_ingot", "Fundición produce lingote")

	var press_recipe = FactoryItemRegistry.get_recipe(&"press_plate")
	assert(press_recipe.required_items.size() == 2, "Prensado requiere 2 lingotes (combinación 2:1)")
	assert(press_recipe.required_items[0].id == &"iron_ingot" and press_recipe.required_items[1].id == &"iron_ingot", "Ambos insumos deben ser lingotes")
	assert(press_recipe.result_item.id == &"reinforced_plate", "Prensado produce plancha reforzada")
	print("   ✅ Items y recetas 1:1 y 2:1 validados")

func _test_end_to_end_plate_production_pipeline() -> void:
	print("\n[4] Verificando pipeline completo de producción de plancha (Extractor -> Horno -> Prensa)...")
	var root_node := Node3D.new()
	root_node.name = "PipelineWorld"
	root.add_child(root_node)

	# 1. Configurar Horno
	var furnace_vis := PartMeshFactory.create_furnace_visual(0.5)
	root_node.add_child(furnace_vis)
	var furnace_ctrl := BlockFurnaceController.new()
	furnace_ctrl.setup(furnace_vis, 0.5)
	root_node.add_child(furnace_ctrl)

	# 2. Configurar Prensa
	var press_vis := PartMeshFactory.create_press_visual(0.5)
	root_node.add_child(press_vis)
	var press_ctrl := BlockPressController.new()
	press_ctrl.setup(press_vis, 0.5)
	root_node.add_child(press_ctrl)

	# Conectar captura de producción
	var ingots_spawned: Array[PickableItem] = []
	furnace_ctrl.ingot_produced.connect(func(item): ingots_spawned.append(item))

	var plates_spawned: Array[PickableItem] = []
	press_ctrl.plate_produced.connect(func(item): plates_spawned.append(item))

	# Simulación: entregar 2 menas de hierro al Horno
	var ore1 := PickableItem.new()
	ore1.data = FactoryItemRegistry.get_item(&"iron_ore")
	root_node.add_child(ore1)

	var ore2 := PickableItem.new()
	ore2.data = FactoryItemRegistry.get_item(&"iron_ore")
	root_node.add_child(ore2)

	# Absorción en el horno
	furnace_ctrl.drop_zone._on_body_entered(ore1)
	furnace_ctrl.drop_zone._on_body_entered(ore2)

	assert(furnace_ctrl.inventory.get_item_count(&"iron_ore") == 2, "Horno debe recibir 2 menas de hierro")

	# Procesar primer crafteo en horno
	furnace_ctrl.processor.step_process(1.6)
	assert(ingots_spawned.size() == 1, "Horno debe haber producido el 1er lingote de hierro")
	assert(ingots_spawned[0].data.id == &"iron_ingot", "El objeto producido debe ser lingote")

	# Procesar segundo crafteo en horno
	furnace_ctrl.processor.step_process(1.6)
	assert(ingots_spawned.size() == 2, "Horno debe haber producido el 2do lingote de hierro")

	# Simulación: transferir los 2 lingotes a la Prensa
	var ingot1: PickableItem = ingots_spawned[0]
	var ingot2: PickableItem = ingots_spawned[1]

	press_ctrl.drop_zone._on_body_entered(ingot1)
	assert(press_ctrl.inventory.get_item_count(&"iron_ingot") == 1, "Prensa tiene 1 lingote (insuficiente para receta)")

	# Con 1 lingote, procesar crafteo NO debe producir plancha
	press_ctrl.processor.step_process(2.1)
	assert(plates_spawned.is_empty(), "Prensa NO debe producir plancha con solo 1 lingote")

	# Entregar segundo lingote
	press_ctrl.drop_zone._on_body_entered(ingot2)
	assert(press_ctrl.inventory.get_item_count(&"iron_ingot") == 2, "Prensa tiene 2 lingotes listos para combinar")

	# Procesar forja/prensado
	press_ctrl.processor.step_process(2.1)
	assert(plates_spawned.size() == 1, "Prensa debe producir exactamente 1 Plancha Reforzada combinando los 2 lingotes")

	var final_plate: PickableItem = plates_spawned[0]
	assert(final_plate.data.id == &"reinforced_plate", "Producto final debe ser 'reinforced_plate'")
	assert(final_plate.data.mass == 2.0, "La plancha debe poseer masa de 2.0 kg")
	assert(final_plate.linear_velocity.length() > 0.1, "La plancha debe ser eyectada con impulso físico hacia adelante")

	final_plate.free()
	root_node.queue_free()
	print("   ✅ Cadena completa de transformación industrial validada: 2 menas -> 2 lingotes -> 1 plancha")
