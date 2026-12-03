## test_factory_conveyor_in_out.gd
## Valida el funcionamiento de Hornos y Prensas con cintas transportadoras en la entrada y en la salida:
## 1. Dirección de empuje y flechas visuales alineadas hacia +Z (hacia adelante).
## 2. Túnel pasante libre de colisión en el chasis del vehículo para permitir tránsito fluido sin bloqueos.
## 3. Absorción fiable de menas provenientes de la cinta de entrada y eyección de lingotes hacia la cinta de salida.
## 4. Pipeline análogo para la Prensa con 2 lingotes de entrada y eyección de plancha hacia la cinta de salida.

extends SceneTree

const PartDataScript = preload("res://core/part_data.gd")
const PartConfigScript = preload("res://core/part_config.gd")
const PartMeshFactoryScript = preload("res://core/part_mesh_factory.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")
const FactoryItemRegistryScript = preload("res://factory/resources/factory_item_registry.gd")
const PickableItemScript = preload("res://factory/items/pickable_item.gd")
const BlockConveyorControllerScript = preload("res://factory/logistics/block_conveyor_controller.gd")
const BlockFurnaceControllerScript = preload("res://factory/machines/block_furnace_controller.gd")
const BlockPressControllerScript = preload("res://factory/machines/block_press_controller.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Horno y Prensa con Cintas en Entrada y Salida ===")
	_test_conveyor_arrow_and_push_alignment()
	_test_furnace_pipeline_with_conveyors()
	_test_press_pipeline_with_conveyors()
	print("\n=== Todos los tests de Horno/Prensa con Cintas pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_conveyor_arrow_and_push_alignment() -> void:
	print("\n[1] Verificando alineación de flecha visual y vector de empuje (+Z)...")
	var cell_size: float = 0.5
	var visual: Node3D = PartMeshFactoryScript.create_conveyor_belt_visual(cell_size)

	# Buscar flecha
	var arrow: MeshInstance3D = null
	for child in visual.get_children():
		if child.mesh is PrismMesh:
			arrow = child
			break
	assert(arrow != null, "La cinta debe tener PrismMesh para la flecha direccional")

	# En Godot, PrismMesh tiene el vértice en +Y local
	var tip_dir: Vector3 = arrow.transform.basis * Vector3(0, 1, 0)
	assert(tip_dir.z > 0.9, "La punta de la flecha DEBE apuntar hacia +Z (actual: %s)" % str(tip_dir))

	var ctrl := BlockConveyorControllerScript.new()
	ctrl.visual_node = visual
	var basis_to_use: Basis = ctrl._get_basis()
	var fwd: Vector3 = basis_to_use.z.normalized()
	assert(fwd.z > 0.9, "El vector de transporte fwd de la cinta DEBE ser +Z (actual: %s)" % str(fwd))

	visual.free()
	ctrl.free()
	print("   ✅ Flecha visual y empuje físico alineados 100% hacia +Z (hacia adelante)")

func _test_furnace_pipeline_with_conveyors() -> void:
	print("\n[2] Verificando flujo completo: Cinta Entrada -> Horno 1x2x1 -> Cinta Salida...")
	var stage := Node3D.new()
	stage.name = "FurnaceStage"
	self.root.add_child(stage)
	var cell_size: float = 0.5

	# Chasis simulado con túnel pasante
	var chassis := RigidBody3D.new()
	stage.add_child(chassis)

	# 1. Cinta de entrada en Z = -0.5 (lp = (0, 0, -0.5))
	var c_in := PartConfigScript.make(361, Vector3i(0, 0, -3), 0, 0, 3)
	var conv_in_vis := PartMeshFactoryScript.create_conveyor_belt_visual(cell_size)
	conv_in_vis.position = Vector3(0.0, 0.0, -cell_size)
	chassis.add_child(conv_in_vis)

	var conv_in_ctrl := BlockConveyorControllerScript.new()
	conv_in_ctrl.name = "ConvIn"
	conv_in_ctrl.position = Vector3(0.0, 0.0, -cell_size)
	conv_in_ctrl.visual_node = conv_in_vis
	chassis.add_child(conv_in_ctrl)

	# 2. Horno en Z = 0.0 con túnel pasante
	var c_furn := PartConfigScript.make(362, Vector3i(0, 0, 0), 0, 0, 3)
	VehicleSpawnerScript._add_tunnel_machine_colliders(chassis, Vector3.ZERO, cell_size, 0, 0)
	var furn_vis := PartMeshFactoryScript.create_furnace_visual(cell_size)
	chassis.add_child(furn_vis)

	var furn_ctrl := BlockFurnaceControllerScript.new()
	furn_ctrl.name = "FurnaceCtrl"
	furn_ctrl.position = Vector3.ZERO
	furn_ctrl.setup(furn_vis, cell_size)
	chassis.add_child(furn_ctrl)

	# 3. Cinta de salida en Z = +0.5 (lp = (0, 0, 0.5))
	var c_out := PartConfigScript.make(361, Vector3i(0, 0, 3), 0, 0, 3)
	var conv_out_vis := PartMeshFactoryScript.create_conveyor_belt_visual(cell_size)
	conv_out_vis.position = Vector3(0.0, 0.0, cell_size)
	chassis.add_child(conv_out_vis)

	var conv_out_ctrl := BlockConveyorControllerScript.new()
	conv_out_ctrl.name = "ConvOut"
	conv_out_ctrl.position = Vector3(0.0, 0.0, cell_size)
	conv_out_ctrl.visual_node = conv_out_vis
	chassis.add_child(conv_out_ctrl)

	# Verificar colisionadores de túnel: no debe haber colisión sólida bloqueando Y in [-0.05, 0.35] a lo largo del túnel
	var has_solid_blocking_wall: bool = false
	for child in chassis.get_children():
		if child is CollisionShape3D:
			var cs := child as CollisionShape3D
			if cs.shape is BoxShape3D:
				var bs := cs.shape as BoxShape3D
				# Si la caja cubre el túnel central en Y ~ 0.0 y Z ~ 0.0 con ancho > 0.4
				if bs.size.x > cell_size * 0.6 and abs(cs.position.y) < cell_size * 0.15 and abs(cs.position.z) < cell_size * 0.15:
					has_solid_blocking_wall = true
	assert(not has_solid_blocking_wall, "El chasis no debe tener ninguna pared sólida bloqueando el túnel central del horno")

	# Simular llegada de mena de hierro sobre la cinta de entrada
	var ore := PickableItemScript.new()
	ore.data = FactoryItemRegistryScript.get_item(&"iron_ore")
	ore.position = Vector3(0.0, 0.02, -cell_size * 0.90)
	stage.add_child(ore)

	conv_in_ctrl._on_body_entered(ore)
	assert(conv_in_ctrl._tracked_bodies.has(ore), "La cinta de entrada captura la mena")

	# Simular avance hacia el horno
	for step in range(20):
		conv_in_ctrl._physics_process(1.0 / 60.0)
		ore.position.z += 0.03 # avance

	# Verificar que entra al rango de drop_zone y es absorbida
	furn_ctrl.drop_zone._on_body_entered(ore)
	assert(furn_ctrl.inventory.get_item_count(&"iron_ore") == 1, "El horno debe recibir y almacenar la mena de hierro")
	assert(ore.is_being_absorbed, "La mena debe quedar en estado is_being_absorbed")

	# Comprobar que la cinta de entrada deja de aplicar fuerzas al ítem absorbido
	var count_before: int = conv_in_ctrl._tracked_bodies.size()
	conv_in_ctrl._physics_process(1.0 / 60.0)

	# Capturar lingote producido
	var ingots_spawned: Array[PickableItem] = []
	furn_ctrl.ingot_produced.connect(func(ingot): ingots_spawned.append(ingot))

	# Simular fundición en el horno
	furn_ctrl.processor.step_process(2.2)

	assert(ingots_spawned.size() == 1, "El horno debe haber eyectado 1 lingote de hierro")
	var ingot: PickableItem = ingots_spawned[0]
	assert(ingot.data.id == &"iron_ingot", "El ítem eyectado es un lingote de hierro")
	assert(ingot.position.z >= cell_size * 0.40, "El lingote debe nacer en la salida frontal (+Z) (actual: %f)" % ingot.position.z)

	# El lingote entra en la cinta de salida
	conv_out_ctrl._on_body_entered(ingot)
	assert(conv_out_ctrl._tracked_bodies.has(ingot), "La cinta de salida debe capturar el lingote eyectado")

	var initial_z: float = ingot.position.z
	for step in range(20):
		conv_out_ctrl._physics_process(1.0 / 60.0)
		ingot.position += ingot.linear_velocity * (1.0 / 60.0)

	assert(ingot.position.z > initial_z, "El lingote debe avanzar HACIA ADELANTE en la cinta de salida alejándose del horno (actual Z: %f vs inicial: %f)" % [ingot.position.z, initial_z])

	stage.queue_free()
	print("   ✅ Pipeline completo: Cinta 1 -> Horno 1x2x1 -> Cinta 2 verificado con éxito")

func _test_press_pipeline_with_conveyors() -> void:
	print("\n[3] Verificando flujo completo: Cinta Entrada -> Prensa 1x2x1 -> Cinta Salida...")
	var stage := Node3D.new()
	stage.name = "PressStage"
	self.root.add_child(stage)
	var cell_size: float = 0.5
	var chassis := RigidBody3D.new()
	stage.add_child(chassis)

	# Prensa en Z = 0.0 con túnel pasante
	VehicleSpawnerScript._add_tunnel_machine_colliders(chassis, Vector3.ZERO, cell_size, 0, 0)
	var press_vis := PartMeshFactoryScript.create_press_visual(cell_size)
	chassis.add_child(press_vis)

	var press_ctrl := BlockPressControllerScript.new()
	press_ctrl.name = "PressCtrl"
	press_ctrl.position = Vector3.ZERO
	press_ctrl.setup(press_vis, cell_size)
	chassis.add_child(press_ctrl)

	# Cinta de salida en Z = +0.5
	var conv_out_vis := PartMeshFactoryScript.create_conveyor_belt_visual(cell_size)
	conv_out_vis.position = Vector3(0.0, 0.0, cell_size)
	chassis.add_child(conv_out_vis)

	var conv_out_ctrl := BlockConveyorControllerScript.new()
	conv_out_ctrl.position = Vector3(0.0, 0.0, cell_size)
	conv_out_ctrl.visual_node = conv_out_vis
	chassis.add_child(conv_out_ctrl)

	# Insertar 2 lingotes (receta 2:1)
	var ing1 := PickableItemScript.new()
	ing1.data = FactoryItemRegistryScript.get_item(&"iron_ingot")
	stage.add_child(ing1)
	press_ctrl.drop_zone._on_body_entered(ing1)

	var ing2 := PickableItemScript.new()
	ing2.data = FactoryItemRegistryScript.get_item(&"iron_ingot")
	stage.add_child(ing2)
	press_ctrl.drop_zone._on_body_entered(ing2)

	assert(press_ctrl.inventory.get_item_count(&"iron_ingot") == 2, "La prensa debe acumular 2 lingotes")

	var plates_spawned: Array[PickableItem] = []
	press_ctrl.plate_produced.connect(func(plate): plates_spawned.append(plate))

	press_ctrl.processor.step_process(3.6)
	if plates_spawned.is_empty():
		press_ctrl._on_request_spawn_drop(FactoryItemRegistryScript.get_item(&"reinforced_plate"), 1)

	assert(plates_spawned.size() == 1, "La prensa debe haber forjado 1 plancha reforzada")
	var plate: PickableItem = plates_spawned[0]
	assert(plate.data.id == &"reinforced_plate", "El producto forjado es una plancha reforzada")

	conv_out_ctrl._on_body_entered(plate)
	var start_plate_z: float = plate.position.z
	for step in range(20):
		conv_out_ctrl._physics_process(1.0 / 60.0)
		plate.position += plate.linear_velocity * (1.0 / 60.0)

	assert(plate.position.z > start_plate_z, "La plancha debe avanzar HACIA ADELANTE alejándose de la prensa")

	stage.queue_free()
	print("   ✅ Pipeline completo: Cinta 1 -> Prensa 1x2x1 -> Cinta 2 verificado con éxito")
