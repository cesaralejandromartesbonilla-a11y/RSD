## test_factory_sell_and_storage.gd
## Test suite para los bloques terminales de factoría en RSD (Terminal de Venta y Tolva de Almacén).

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartRegistry = preload("res://core/part_registry.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const PartConfig = preload("res://core/part_config.gd")
const FactoryItemRegistry = preload("res://factory/resources/factory_item_registry.gd")
const BlockSellZoneController = preload("res://factory/machines/block_sell_zone_controller.gd")
const BlockStorageHopperController = preload("res://factory/machines/block_storage_hopper_controller.gd")
const PickableItem = preload("res://factory/items/pickable_item.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Terminal de Venta y Almacenamiento (Etapa 6 - Factorías) ===")

	_test_part_data_and_registry()
	_test_visual_nodes_and_ghosts()
	_test_sell_zone_runtime()
	_test_storage_hopper_runtime()

	print("\n=== Todos los tests de Venta y Almacén pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_part_data_and_registry() -> void:
	print("\n[1] Verificando PartData y PartRegistry para Venta (364) y Almacén (365)...")
	var sell_id: int = PartEnums.PartType.PART_SELL_ZONE
	var hopper_id: int = PartEnums.PartType.PART_STORAGE_HOPPER

	assert(sell_id == 364, "ID de PART_SELL_ZONE debe ser 364")
	assert(hopper_id == 365, "ID de PART_STORAGE_HOPPER debe ser 365")

	assert(PartData.is_sell_zone(sell_id), "is_sell_zone debe ser true para 364")
	assert(!PartData.is_sell_zone(hopper_id), "is_sell_zone debe ser false para 365")
	assert(PartData.is_storage_hopper(hopper_id), "is_storage_hopper debe ser true para 365")
	assert(!PartData.is_storage_hopper(sell_id), "is_storage_hopper debe ser false para 364")

	assert(!PartData.is_extensible(sell_id), "Venta no debe ser extensible")
	assert(!PartData.is_extensible(hopper_id), "Tolva de almacén no debe ser extensible")

	assert(PartData.get_part_name(sell_id) == "Terminal de Venta", "Nombre de terminal de venta")
	assert(PartData.get_part_name(hopper_id) == "Tolva de Almacén", "Nombre de tolva de almacén")

	var reg: Node = PartRegistry.new()
	reg._register_mvp_parts()
	var sell_entry = reg.get_entry(sell_id)
	assert(sell_entry != null and sell_entry.unlocked and sell_entry.category == 5, "Venta en FACTORIES (5)")
	var hopper_entry = reg.get_entry(hopper_id)
	assert(hopper_entry != null and hopper_entry.unlocked and hopper_entry.category == 5, "Almacén en FACTORIES (5)")
	reg.free()
	print("   ✅ Metadatos, protecciones y categoría FACTORIES (5) verificados")

func _test_visual_nodes_and_ghosts() -> void:
	print("\n[2] Verificando mallas 3D, marcadores y ghosts...")
	var sell_cfg := PartConfig.make(PartEnums.PartType.PART_SELL_ZONE, Vector3i.ZERO, 0, 0)
	var sell_vis: Node3D = PartMeshFactory.create_visual_node(sell_cfg, 0.5)
	assert(sell_vis != null, "Visual de venta creado")
	assert(sell_vis.find_child("AbsorbMarker", true, false) != null, "Venta debe tener AbsorbMarker")

	var hopper_cfg := PartConfig.make(PartEnums.PartType.PART_STORAGE_HOPPER, Vector3i.ZERO, 0, 0)
	var hopper_vis: Node3D = PartMeshFactory.create_visual_node(hopper_cfg, 0.5)
	assert(hopper_vis != null, "Visual de tolva creado")
	assert(hopper_vis.find_child("DropMarker", true, false) != null, "Tolva debe tener DropMarker")
	assert(hopper_vis.find_child("EjectMarker", true, false) != null, "Tolva debe tener EjectMarker")

	var ghost_sell = PartMeshFactory.get_part_ghost_mesh_and_scale(364, 0.5)
	assert(ghost_sell.mesh != null, "Ghost de venta no nulo")
	var ghost_hopper = PartMeshFactory.get_part_ghost_mesh_and_scale(365, 0.5)
	assert(ghost_hopper.mesh != null, "Ghost de tolva no nulo")

	sell_vis.free()
	hopper_vis.free()
	print("   ✅ Geometrías, marcadores de absorción y mallas ghost comprobados")

func _test_sell_zone_runtime() -> void:
	print("\n[3] Verificando absorción y liquidación económica en BlockSellZoneController...")
	var root_node := Node3D.new()
	root.add_child(root_node)

	var sell_vis := PartMeshFactory.create_sell_zone_visual(0.5)
	root_node.add_child(sell_vis)

	var sell_ctrl := BlockSellZoneController.new()
	sell_ctrl.setup(sell_vis, 0.5)
	root_node.add_child(sell_ctrl)

	var sold_events: Array[Dictionary] = []
	sell_ctrl.item_sold.connect(func(data, earned, total):
		sold_events.append({ "item": data.id, "earned": earned, "total": total })
	)

	# Vender mena (10 créditos)
	var ore := PickableItem.new()
	ore.data = FactoryItemRegistry.get_item(&"iron_ore")
	root_node.add_child(ore)
	sell_ctrl._on_body_entered(ore)

	assert(sold_events.size() == 1, "Debe registrar 1 venta")
	assert(sold_events[0].earned == 10, "Mena debe generar 10 créditos")
	assert(sold_events[0].total == 10, "Total créditos debe ser 10")

	# Vender plancha reforzada (110 créditos)
	var plate := PickableItem.new()
	plate.data = FactoryItemRegistry.get_item(&"reinforced_plate")
	root_node.add_child(plate)
	sell_ctrl._on_body_entered(plate)

	assert(sold_events.size() == 2, "Debe registrar 2da venta")
	assert(sold_events[1].earned == 110, "Plancha debe generar 110 créditos")
	assert(sold_events[1].total == 120, "Total créditos debe ser 120 (10 + 110)")

	root_node.queue_free()
	print("   ✅ Liquidación económica verificada con precisión ($120 acumulados)")

func _test_storage_hopper_runtime() -> void:
	print("\n[4] Verificando almacenamiento y extracción en BlockStorageHopperController...")
	var root_node := Node3D.new()
	root.add_child(root_node)

	var hopper_vis := PartMeshFactory.create_storage_hopper_visual(0.5)
	root_node.add_child(hopper_vis)

	var hopper_ctrl := BlockStorageHopperController.new()
	hopper_ctrl.setup(hopper_vis, 0.5)
	root_node.add_child(hopper_ctrl)

	# Almacenar 3 items
	var ore := PickableItem.new()
	ore.data = FactoryItemRegistry.get_item(&"iron_ore")
	root_node.add_child(ore)

	var ingot := PickableItem.new()
	ingot.data = FactoryItemRegistry.get_item(&"iron_ingot")
	root_node.add_child(ingot)

	var plate := PickableItem.new()
	plate.data = FactoryItemRegistry.get_item(&"reinforced_plate")
	root_node.add_child(plate)

	hopper_ctrl.drop_zone._on_body_entered(ore)
	hopper_ctrl.drop_zone._on_body_entered(ingot)
	hopper_ctrl.drop_zone._on_body_entered(plate)

	assert(hopper_ctrl.inventory.stored_items.size() == 3, "Tolva debe almacenar los 3 ítems")
	assert(hopper_ctrl.inventory.get_item_count(&"reinforced_plate") == 1, "Tiene 1 plancha")
	assert(hopper_ctrl.inventory.get_item_count(&"iron_ingot") == 1, "Tiene 1 lingote")
	assert(hopper_ctrl.inventory.get_item_count(&"iron_ore") == 1, "Tiene 1 mena")

	# Dispensar / Extraer la plancha
	var dispensed = hopper_ctrl.dispense_item("reinforced_plate")
	assert(dispensed != null, "Debe dispensar la plancha")
	assert(dispensed.data.id == &"reinforced_plate", "Item dispensado es la plancha")
	assert(hopper_ctrl.inventory.stored_items.size() == 2, "Quedan 2 ítems en la tolva")

	dispensed.free()
	root_node.queue_free()
	print("   ✅ Buffer de almacenamiento masivo y extracción selectiva verificados")
