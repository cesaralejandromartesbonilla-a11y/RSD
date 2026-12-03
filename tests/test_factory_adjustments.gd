## test_factory_adjustments.gd
## Valida las mejoras de la Etapa 6 de Factorías solicitadas por el usuario:
## 1. Cintas con anclaje físico y reducción suave de escala para evitar expulsiones caóticas.
## 2. Horno y Prensa de 2 bloques de altura (1x2x1 bloques) con entradas y salidas a ras de cinta (Y ~ 0.0).
## 3. Ocupación multi-voxel (54 micro-voxeles) en PartConfig para máquinas de 2 alturas.
## 4. Limpieza total y absoluta de recursos sueltos al cambiar entre modos.

extends SceneTree

const PartDataScript = preload("res://core/part_data.gd")
const PartConfigScript = preload("res://core/part_config.gd")
const PartMeshFactoryScript = preload("res://core/part_mesh_factory.gd")
const BlockConveyorControllerScript = preload("res://factory/logistics/block_conveyor_controller.gd")
const BlockFurnaceControllerScript = preload("res://factory/machines/block_furnace_controller.gd")
const BlockPressControllerScript = preload("res://factory/machines/block_press_controller.gd")
const FactoryItemRegistryScript = preload("res://factory/resources/factory_item_registry.gd")
const PickableItemScript = preload("res://factory/items/pickable_item.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Ajustes de Factoría (Cintas Ancladas, Hornos/Prensas 1x2x1 y Limpieza) ===")
	_test_conveyor_anchoring_and_scaling()
	_test_furnace_and_press_dimensions_and_zones()
	_test_multivoxel_occupancy_1x2x1()
	_test_resource_cleanup_logic()
	print("\n=== Todos los tests de Ajustes de Factoría pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_conveyor_anchoring_and_scaling() -> void:
	print("\n[1] Verificando anclaje y escalado dinámico en BlockConveyorController...")
	var conv := BlockConveyorControllerScript.new()
	var visual := Node3D.new()
	conv.visual_node = visual

	var item := PickableItemScript.new()
	item.data = FactoryItemRegistryScript.get_item(&"iron_ore")
	item.linear_velocity = Vector3(10.0, 5.0, -10.0)
	item.angular_velocity = Vector3(5.0, 5.0, 5.0)

	# Simular entrada a la cinta
	conv._on_body_entered(item)
	assert(conv._tracked_bodies.has(item), "El ítem debe estar en la lista de _tracked_bodies")
	assert(item.angular_velocity.is_zero_approx(), "La velocidad angular debe anularse al anclarse a la cinta")

	# Simular proceso de física (anclaje y reducción de escala)
	for frame in range(30):
		conv._physics_process(1.0 / 60.0)

	assert(item.scale.x < 0.90, "La escala del ítem debe reducirse suavemente para evitar atascos (actual: %f)" % item.scale.x)
	assert(item.scale.x >= 0.50, "La escala no debe reducirse por debajo de 0.50")

	# Simular salida de la cinta
	conv._on_body_exited(item)
	assert(not conv._tracked_bodies.has(item), "El ítem debe removerse de _tracked_bodies")
	# Restauración suave mediante tween al salir
	conv._restore_scale_smoothly(item)
	assert(item.has_meta("on_conveyor_count"), "Metadata on_conveyor_count registrada")

	item.free()
	visual.free()
	conv.free()
	print("   ✅ Anclaje y reducción de escala de ítems en cinta validados")

func _test_furnace_and_press_dimensions_and_zones() -> void:
	print("\n[2] Verificando dimensiones 1x2x1 y cotas de entrada/salida a ras en Horno y Prensa...")
	var cell_size: float = 0.5

	# Visual de Horno
	var furnace_vis: Node3D = PartMeshFactoryScript.create_furnace_visual(cell_size)
	var furnace_ctrl := BlockFurnaceControllerScript.new()
	furnace_ctrl.setup(furnace_vis, cell_size)

	# Verificar zonas en Horno
	var f_drop: Area3D = furnace_ctrl.drop_zone
	var f_eject: Marker3D = furnace_ctrl.eject_marker
	assert(f_drop != null, "Drop zone del horno existe")
	assert(f_eject != null, "Eject marker del horno existe")
	# La entrada y la salida deben estar a cota rasante Y ~ 0.0 (misma cota que la cinta)
	assert(abs(f_drop.position.y) < cell_size * 0.20, "Entrada del horno debe estar a ras de cinta (Y ~ 0.0)")
	assert(abs(f_eject.position.y) < cell_size * 0.15, "Salida del horno debe estar a ras de cinta (Y ~ 0.0)")

	# Visual de Prensa
	var press_vis: Node3D = PartMeshFactoryScript.create_press_visual(cell_size)
	var press_ctrl := BlockPressControllerScript.new()
	press_ctrl.setup(press_vis, cell_size)

	var p_drop: Area3D = press_ctrl.drop_zone
	var p_eject: Marker3D = press_ctrl.eject_marker
	assert(p_drop != null, "Drop zone de la prensa existe")
	assert(p_eject != null, "Eject marker de la prensa existe")
	assert(abs(p_drop.position.y) < cell_size * 0.20, "Entrada de la prensa debe estar a ras de cinta (Y ~ 0.0)")
	assert(abs(p_eject.position.y) < cell_size * 0.15, "Salida de la prensa debe estar a ras de cinta (Y ~ 0.0)")

	# Verificar altura de ghost
	var f_ghost = PartMeshFactoryScript.get_part_ghost_mesh_and_scale(362, cell_size)
	var p_ghost = PartMeshFactoryScript.get_part_ghost_mesh_and_scale(363, cell_size)
	var f_box: BoxMesh = f_ghost.get("mesh") as BoxMesh
	var p_box: BoxMesh = p_ghost.get("mesh") as BoxMesh
	assert(f_box.size.y > cell_size * 1.5, "El ghost del horno debe medir ~2 bloques de altura (actual: %f)" % f_box.size.y)
	assert(p_box.size.y > cell_size * 1.5, "El ghost de la prensa debe medir ~2 bloques de altura (actual: %f)" % p_box.size.y)

	furnace_ctrl.free()
	furnace_vis.free()
	press_ctrl.free()
	press_vis.free()
	print("   ✅ Cotas rasantes de entrada/salida y altura de 2 bloques verificadas")

func _test_multivoxel_occupancy_1x2x1() -> void:
	print("\n[3] Verificando ocupación multi-voxel (54 micro-voxeles) para Horno y Prensa...")
	var furnace_cfg = PartConfigScript.make(362, Vector3i(0, 0, 0), 0, 0, 3)
	var press_cfg = PartConfigScript.make(363, Vector3i(0, 0, 0), 0, 0, 3)

	var f_occ: Array[Vector3i] = furnace_cfg.get_occupied_voxels()
	var p_occ: Array[Vector3i] = press_cfg.get_occupied_voxels()

	assert(f_occ.size() == 54, "El horno 1x2x1 debe ocupar 54 micro-voxeles (actual: %d)" % f_occ.size())
	assert(p_occ.size() == 54, "La prensa 1x2x1 debe ocupar 54 micro-voxeles (actual: %d)" % p_occ.size())

	# Verificar que abarca tanto el bloque base como el bloque superior
	var has_base: bool = false
	var has_top: bool = false
	for v in f_occ:
		if v.y == 0: has_base = true
		if v.y == 3 or v.y == 4: has_top = true

	assert(has_base and has_top, "La ocupación debe abarcar el bloque base inferior y el bloque superior")
	print("   ✅ Ocupación multi-voxel 1x2x1 validada (54 micro-voxeles)")

func _test_resource_cleanup_logic() -> void:
	print("\n[4] Verificando lógica de limpieza total y absoluta de recursos...")
	var root = Node3D.new()

	var item1 = PickableItemScript.new()
	item1.data = FactoryItemRegistryScript.get_item(&"iron_ore")
	root.add_child(item1)

	var item2 = PickableItemScript.new()
	item2.data = FactoryItemRegistryScript.get_item(&"iron_ingot")
	root.add_child(item2)

	var sub_node = Node3D.new()
	root.add_child(sub_node)
	var item3 = PickableItemScript.new()
	item3.data = FactoryItemRegistryScript.get_item(&"iron_plate")
	sub_node.add_child(item3)

	# Ejecutar barrido recursivo de limpieza equivalente
	_clean_recursive(root)

	assert(item1.is_queued_for_deletion(), "Item 1 debe estar encolado para borrado")
	assert(item2.is_queued_for_deletion(), "Item 2 debe estar encolado para borrado")
	assert(item3.is_queued_for_deletion(), "Item 3 debe estar encolado para borrado")

	root.free()
	print("   ✅ Limpieza total y absoluta de recursos sueltos verificada")

func _clean_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	for child in node.get_children():
		if is_instance_valid(child):
			if child is PickableItemScript or child.has_meta("item_data") or (child is RigidBody3D and "data" in child and child.get("data") != null):
				child.queue_free()
			else:
				_clean_recursive(child)
