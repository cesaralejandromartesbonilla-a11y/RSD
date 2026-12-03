## test_factory_pipeline_mvp.gd
## Test suite automatizada para la Etapa 6: Factorías Integradas MVP en RSD.

extends SceneTree

const ItemData = preload("res://factory/resources/item_data.gd")
const RecipeData = preload("res://factory/resources/recipe_data.gd")
const PickableItem = preload("res://factory/items/pickable_item.gd")
const InventoryComponent = preload("res://factory/components/inventory_component.gd")
const BurnerComponent = preload("res://factory/components/burner_component.gd")
const PhysicalDropZone = preload("res://factory/components/physical_drop_zone.gd")
const ProcessorComponent = preload("res://factory/components/processor_component.gd")
const ConveyorBelt3D = preload("res://factory/logistics/conveyor_belt_3d.gd")
const ResourceExtractor = preload("res://factory/machines/resource_extractor.gd")
const FurnaceMachine = preload("res://factory/machines/furnace_machine.gd")
const PressMachine = preload("res://factory/machines/press_machine.gd")
const SellZone = preload("res://factory/machines/sell_zone.gd")
const StorageHopper = preload("res://factory/machines/storage_hopper.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Factorías Integradas MVP (Etapa 6) ===")

	_test_item_and_recipe_data()
	_test_inventory_component()
	_test_burner_component()
	_test_processor_multiset_recipes()
	_test_drop_zone_and_pickable()
	_test_conveyor_belt()
	_test_machines_and_pipeline()

	print("\n=== Todos los tests de Factorías MVP pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _create_ore() -> ItemData:
	var item = ItemData.new()
	item.id = &"iron_ore"
	item.item_name = "Mena de Hierro"
	item.item_category = "raw"
	item.mass = 2.0
	item.base_value = 10
	item.mesh_color = Color(0.45, 0.35, 0.25)
	return item

func _create_ingot() -> ItemData:
	var item = ItemData.new()
	item.id = &"iron_ingot"
	item.item_name = "Lingote de Hierro"
	item.item_category = "refined"
	item.mass = 1.5
	item.base_value = 35
	item.mesh_color = Color(0.85, 0.85, 0.90)
	return item

func _create_plate() -> ItemData:
	var item = ItemData.new()
	item.id = &"reinforced_plate"
	item.item_name = "Plancha Reforzada"
	item.item_category = "component"
	item.mass = 3.0
	item.base_value = 110
	item.mesh_color = Color(0.2, 0.5, 0.9)
	return item

func _test_item_and_recipe_data() -> void:
	print("\n[1] Verificando definición de recursos ItemData y RecipeData...")
	var ore = _create_ore()
	var ingot = _create_ingot()

	var furnace_recipe = RecipeData.new()
	furnace_recipe.id = &"smelt_iron"
	furnace_recipe.recipe_name = "Fundición de Hierro"
	furnace_recipe.required_items = [ore]
	furnace_recipe.result_item = ingot
	furnace_recipe.craft_time = 1.0

	assert(ore.id == &"iron_ore", "ID de mena incorrecto")
	assert(furnace_recipe.required_items.size() == 1, "Debe requerir 1 item de entrada")
	assert(furnace_recipe.result_item.id == &"iron_ingot", "Salida debe ser lingote")
	print("   ✅ Recursos de datos validados correctamente")

func _test_inventory_component() -> void:
	print("\n[2] Verificando operaciones atómicas en InventoryComponent...")
	var inv = InventoryComponent.new()
	inv.max_capacity = 3
	inv.allowed_categories = ["raw", "refined"]

	var ore = _create_ore()
	var plate = _create_plate()

	assert(inv.can_accept(ore) == true, "Debe aceptar categoría 'raw'")
	assert(inv.can_accept(plate) == false, "No debe aceptar categoría 'component'")

	assert(inv.add_item(ore) == true, "Debe agregar mena")
	assert(inv.add_item(ore) == true, "Debe agregar segunda mena")
	assert(inv.add_item(ore) == true, "Debe agregar tercera mena")
	assert(inv.is_full() == true, "El inventario debe estar lleno con 3 items")
	assert(inv.add_item(ore) == false, "Debe rechazar al exceder capacidad máxima")

	assert(inv.get_item_count("Mena de Hierro") == 3, "Debe contar 3 menas")
	var extracted = inv.extract_item_by_name("Mena de Hierro")
	assert(extracted != null and extracted.item_name == "Mena de Hierro", "Debe extraer por nombre")
	assert(inv.stored_items.size() == 2, "Deben quedar 2 items")

	inv.clear_inventory()
	assert(inv.is_empty() == true, "El inventario debe quedar vacío tras limpiar")
	inv.free()
	print("   ✅ Capacidad, filtros, inserción y extracción atómica validadas")

func _test_burner_component() -> void:
	print("\n[3] Verificando control térmico en BurnerComponent...")
	var burner = BurnerComponent.new()
	assert(burner.is_burning == false, "Burner debe iniciar apagado")

	burner.add_fuel(5.0)
	assert(burner.is_burning == true, "Debe encenderse con combustible")
	assert(burner.get_remaining_time() == 5.0, "Tiempo restante debe ser 5.0s")

	burner._process(2.0)
	assert(is_equal_approx(burner.get_remaining_time(), 3.0), "Debe restar 2.0s de combustible")
	burner._process(4.0)
	assert(burner.is_burning == false, "Debe apagarse cuando se agota el combustible")
	burner.free()
	print("   ✅ Ciclo térmico de combustible validado")

func _test_processor_multiset_recipes() -> void:
	print("\n[4] Verificando ProcessorComponent con recetas compuestas 2:1...")
	var input_inv = InventoryComponent.new()
	input_inv.max_capacity = 6
	var output_inv = InventoryComponent.new()
	output_inv.max_capacity = 6

	var ingot = _create_ingot()
	var plate = _create_plate()

	# Receta 2:1: 2 Lingotes -> 1 Plancha
	var press_recipe = RecipeData.new()
	press_recipe.id = &"press_plate"
	press_recipe.recipe_name = "Prensado de Plancha"
	press_recipe.required_items = [ingot, ingot] # Requiere 2 lingotes
	press_recipe.result_item = plate
	press_recipe.craft_time = 0.5

	var processor = ProcessorComponent.new()
	processor.input_inv = input_inv
	processor.output_inv = output_inv
	processor.recipes = [press_recipe]
	processor.is_automatic = true

	# Caso A: Solo 1 lingote ingresado (no debe iniciar)
	input_inv.add_item(ingot)
	processor.step_process(0.1)
	assert(processor.current_state == "IDLE", "Con solo 1 lingote el procesador debe permanecer IDLE")
	assert(processor.current_recipe == null, "No debe iniciar receta con ingredientes incompletos")

	# Caso B: Se ingresa el 2º lingote (debe detectar y arrancar automáticamente)
	input_inv.add_item(ingot)
	processor.step_process(0.1)
	assert(processor.current_state == "WORKING", "Con 2 lingotes debe pasar a WORKING")
	assert(processor.current_recipe == press_recipe, "Debe seleccionar la receta de prensado")

	# Avanzar hasta terminar la receta
	processor.step_process(0.5)
	assert(input_inv.stored_items.is_empty() == true, "Debe haber consumido los 2 lingotes del inventario")
	assert(output_inv.get_item_count("Plancha Reforzada") == 1, "Debe haber entregado 1 plancha en output_inv")

	processor.free()
	input_inv.free()
	output_inv.free()
	print("   ✅ Procesado multiset 2:1 y consumo de ingredientes comprobados")

func _test_drop_zone_and_pickable() -> void:
	print("\n[5] Verificando detección y absorción física en PhysicalDropZone...")
	var inv = InventoryComponent.new()
	var drop_zone = PhysicalDropZone.new()
	drop_zone.target_inventory = inv

	var ore = _create_ore()
	var pickable = PickableItem.new()
	pickable.data = ore
	pickable._ready()

	assert(pickable.mass == 2.0, "La masa del PickableItem debe reflejar ItemData")
	assert(pickable.is_in_group("pickable_items"), "Debe pertenecer al grupo pickable_items")

	# Simular detección en drop zone
	var absorbed_items: Array = []
	drop_zone.item_absorbed.connect(func(item): absorbed_items.append(item))
	drop_zone._on_body_entered(pickable)

	assert(absorbed_items.size() == 1 and absorbed_items[0] == ore, "DropZone debe absorber la mena")
	assert(inv.get_item_count("Mena de Hierro") == 1, "El inventario debe contener la mena absorbida")
	assert(pickable.is_being_absorbed == true, "El ítem debe marcarse como en absorción")

	pickable.free()
	drop_zone.free()
	inv.free()
	print("   ✅ Detección y absorción fluida de RigidBody comprobada")

func _test_conveyor_belt() -> void:
	print("\n[6] Verificando cinta transportadora física ConveyorBelt3D...")
	var belt = ConveyorBelt3D.new()
	belt.belt_speed = 3.0
	belt._ready()

	assert(belt.constant_linear_velocity.length() > 0.0, "Debe asignar constant_linear_velocity")
	belt.update_speed(4.5)
	assert(is_equal_approx(belt.constant_linear_velocity.length(), 4.5), "Debe actualizar velocidad dinámica")
	belt.free()
	print("   ✅ Impulso lineal de cinta transportadora validado")

func _test_machines_and_pipeline() -> void:
	print("\n[7] Verificando flujo completo del Pipeline MVP (Extractor -> Horno -> Prensa -> Venta)...")
	var ore = _create_ore()
	var ingot = _create_ingot()
	var plate = _create_plate()

	# Receta Horno: 1 Mena -> 1 Lingote
	var r_furnace = RecipeData.new()
	r_furnace.id = &"r_furnace"
	r_furnace.recipe_name = "Fundir Mena"
	r_furnace.required_items = [ore]
	r_furnace.result_item = ingot
	r_furnace.craft_time = 0.2

	# Receta Prensa: 2 Lingotes -> 1 Plancha
	var r_press = RecipeData.new()
	r_press.id = &"r_press"
	r_press.recipe_name = "Prensa 2:1"
	r_press.required_items = [ingot, ingot]
	r_press.result_item = plate
	r_press.craft_time = 0.2

	# 1. Extractor
	var extractor = ResourceExtractor.new()
	extractor.resource_data = ore
	extractor._ready()
	var spawned_ore1 = extractor.spawn_resource()
	var spawned_ore2 = extractor.spawn_resource()
	assert(spawned_ore1 != null and spawned_ore2 != null, "Extractor debe instanciar 2 menas")

	# 2. Horno
	var furnace = FurnaceMachine.new()
	furnace.input_recipe = r_furnace
	furnace._ready()

	# Simular entrada de 2 menas al horno
	furnace.drop_zone._on_body_entered(spawned_ore1)
	furnace.drop_zone._on_body_entered(spawned_ore2)
	assert(furnace.inventory.get_item_count("Mena de Hierro") == 2, "Horno debe tener 2 menas en cola")

	# Procesar primera mena en horno
	var ingots_produced: Array[PickableItem] = []
	furnace.ingot_produced.connect(func(item): ingots_produced.append(item))

	furnace.processor.step_process(0.25)
	assert(ingots_produced.size() == 1, "Horno debe eyectar 1er lingote refinado")

	# Procesar segunda mena en horno
	furnace.processor.step_process(0.25)
	assert(ingots_produced.size() == 2, "Horno debe eyectar 2º lingote refinado")

	# 3. Prensa Mecánica (Combinadora 2:1)
	var press = PressMachine.new()
	press.combination_recipe = r_press
	press._ready()

	var plates_produced: Array[PickableItem] = []
	press.plate_produced.connect(func(item): plates_produced.append(item))

	# Introducir lingote 1 -> no debe salir plancha aún
	press.drop_zone._on_body_entered(ingots_produced[0])
	press.processor.step_process(0.25)
	assert(plates_produced.is_empty(), "Con 1 solo lingote la prensa no produce plancha")

	# Introducir lingote 2 -> debe activarse y producir plancha
	press.drop_zone._on_body_entered(ingots_produced[1])
	press.processor.step_process(0.25)
	assert(plates_produced.size() == 1, "Con 2 lingotes la prensa debe eyectar 1 plancha reforzada")

	# 4. Zona de Venta / Liquidación
	var sell_zone = SellZone.new()
	sell_zone._ready()
	var credits_signal_received: Array = []
	sell_zone.item_sold.connect(func(_it, val, _tot): credits_signal_received.append(val))

	sell_zone._on_body_entered(plates_produced[0])
	assert(sell_zone.total_credits == plate.base_value, "Zona de venta debe otorgar valor de la plancha (110 créditos)")
	assert(credits_signal_received.size() == 1 and credits_signal_received[0] == 110, "Señal item_sold debe emitir los créditos correctos")

	# 5. Tolva de Almacén / Stock alternativo
	var hopper = StorageHopper.new()
	hopper._ready()
	var extra_plate = PickableItem.new()
	extra_plate.data = plate
	hopper.drop_zone._on_body_entered(extra_plate)
	assert(hopper.inventory.get_item_count("Plancha Reforzada") == 1, "Tolva debe almacenar la plancha")
	var dispensed = hopper.dispense_item()
	assert(dispensed != null and dispensed.data.id == &"reinforced_plate", "Tolva debe ser capaz de dispensar stock")

	# Limpieza
	extractor.free()
	furnace.free()
	press.free()
	sell_zone.free()
	hopper.free()
	dispensed.free()

	print("   ✅ Pipeline completo simulado con éxito (Extractor -> Horno -> Prensa 2:1 -> Venta/Silo)")
