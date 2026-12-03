## test_microvoxels_graph.gd
## TDD Test para la indexación espacial multi-voxel en VehicleGraph.
##
## Verifica:
## 1. can_place_part y add_part con huellas multi-voxel.
## 2. Coexistencia de bloque de chasis (24 voxeles) y eje pasante (3 voxeles en el túnel).
## 3. Rechazo de piezas que solapan voxeles ocupados (can_place_part == false).
## 4. remove_part libera exactamente los voxeles de la pieza y mantiene piezas coexistentes.
## 5. get_part_at_voxel retorna la pieza correcta para cada micro-voxel.
## 6. get_connected_components detecta conectividad multi-voxel (adyacencia Manhattan == 1)
##    e islas desconectadas.

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")

func _init() -> void:
	print("\n=== RSD Micro-Voxels VehicleGraph Tests ===\n")
	_test_chassis_and_coaxial_axle_coexistence()
	_test_collision_rejection()
	_test_part_removal_and_voxel_freeing()
	_test_get_part_at_voxel()
	_test_connected_components_multi_voxel()
	print("\n=== Todos los tests de VehicleGraph multi-voxel pasaron exitosamente ✅ ===\n")
	quit(0)

func _test_chassis_and_coaxial_axle_coexistence() -> void:
	print("[1] Verificando colocación y coexistencia de bloque y eje coaxial pasante...")
	var graph: Node = VehicleGraphScript.new()

	var chassis := PartConfig.make(
		PartEnums.PartType.PART_PIN_ROUND_2X1,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)

	assert(graph.can_place_part(chassis), "can_place_part(chassis) debe ser true en grafo vacío")
	var ok_chassis: bool = graph.add_part(chassis)
	assert(ok_chassis, "add_part(chassis) debe retornar true")
	assert(graph.part_count() == 1, "part_count debe ser 1")

	# Verificar que los 24 voxeles están registrados en el grafo
	var chassis_voxels: Array[Vector3i] = chassis.get_occupied_voxels()
	assert(chassis_voxels.size() == 24, "Chassis debe tener 24 voxeles")
	for v in chassis_voxels:
		assert(graph.get_part_at_voxel(v) == chassis, "Voxel %s debe pertenecer al chasis" % str(v))

	# Verificar que el túnel central está libre
	var tunnel: Array[Vector3i] = [Vector3i(-1, 0, 0), Vector3i(0, 0, 0), Vector3i(1, 0, 0)]
	for tv in tunnel:
		assert(graph.get_part_at_voxel(tv) == null, "Voxel del túnel %s debe estar libre" % str(tv))

	# Ahora colocar un eje a lo largo de EAST que pasa por el túnel
	var axle := PartConfig.make(
		PartEnums.PartType.PART_AXIS_1X4,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)
	assert(graph.can_place_part(axle), "can_place_part(axle) debe ser true (atraviesa el túnel libre)")
	var ok_axle: bool = graph.add_part(axle)
	assert(ok_axle, "add_part(axle) debe tener éxito")
	assert(graph.part_count() == 2, "part_count debe ser 2 (chasis + eje coexistiendo)")

	# Ambos coexisten: túnel ocupado por el eje, periferia por el chasis
	for tv in tunnel:
		assert(graph.get_part_at_voxel(tv) == axle, "Voxel del túnel %s debe pertenecer al eje" % str(tv))
	for v in chassis_voxels:
		assert(graph.get_part_at_voxel(v) == chassis, "Voxel %s debe seguir perteneciendo al chasis" % str(v))

	graph.free()
	print("   ✅ Coexistencia pacífica de chasis y eje coaxial validada")

func _test_collision_rejection() -> void:
	print("\n[2] Verificando rechazo de colocación por colisión de micro-voxeles...")
	var graph: Node = VehicleGraphScript.new()

	var chassis := PartConfig.make(
		PartEnums.PartType.PART_PIN_ROUND_2X1,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)
	graph.add_part(chassis)

	# Intentar colocar otro bloque que solapa parcialmente en sus voxeles sólidos
	# Bloque en (1, 0, 0) solapará con el bloque en (0, 0, 0)
	var overlapping_block := PartConfig.make(
		PartEnums.PartType.PART_PIN_ROUND_2X1,
		Vector3i(1, 0, 0),
		PartEnums.PartDirection.EAST,
		0
	)
	assert(not graph.can_place_part(overlapping_block), "can_place_part debe rechazar pieza solapada")
	var ok: bool = graph.add_part(overlapping_block)
	assert(not ok, "add_part no debe permitir colocar pieza solapada")
	assert(graph.part_count() == 1, "part_count debe seguir siendo 1")

	# Intentar colocar un eje que cruza perpendicularmente colisionando con los laterales
	var perp_axle := PartConfig.make(
		PartEnums.PartType.PART_AXIS_1X4,
		Vector3i.ZERO,
		PartEnums.PartDirection.NORTH, # Cruza perpendicular al túnel EAST
		0
	)
	assert(not graph.can_place_part(perp_axle), "Eje perpendicular al túnel debe colisionar con paredes")
	assert(not graph.add_part(perp_axle), "add_part de eje perpendicular debe fallar")

	graph.free()
	print("   ✅ Rechazo de colisiones verificado correctamente")

func _test_part_removal_and_voxel_freeing() -> void:
	print("\n[3] Verificando liberación de voxeles al remover piezas...")
	var graph: Node = VehicleGraphScript.new()

	var chassis := PartConfig.make(
		PartEnums.PartType.PART_PIN_ROUND_2X1,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)
	var axle := PartConfig.make(
		PartEnums.PartType.PART_AXIS_1X4,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)

	graph.add_part(chassis)
	graph.add_part(axle)
	assert(graph.part_count() == 2)

	# Remover el chasis: sus 24 voxeles deben quedar libres, pero el eje debe permanecer
	var ok_rm: bool = graph.remove_part(chassis)
	assert(ok_rm, "remove_part(chassis) debe ser true")
	assert(graph.part_count() == 1, "part_count debe ser 1 tras remover chasis")
	assert(graph.has_part(axle), "El eje debe seguir presente")
	assert(not graph.has_part(chassis), "El chasis no debe estar en el grafo")

	# Los 24 voxeles del chasis deben ser null
	for v in chassis.get_occupied_voxels():
		assert(graph.get_part_at_voxel(v) == null, "Voxel %s debe haber quedado libre" % str(v))

	# Los 3 voxeles del eje deben seguir perteneciendo al eje
	for tv in axle.get_occupied_voxels():
		assert(graph.get_part_at_voxel(tv) == axle, "Voxel del eje %s debe conservarse" % str(tv))

	# Ahora podemos volver a colocar otro chasis idéntico
	assert(graph.can_place_part(chassis), "Debe poder colocarse un nuevo chasis ahora que los voxeles están libres")
	assert(graph.add_part(chassis), "add_part del nuevo chasis debe tener éxito")
	assert(graph.part_count() == 2)

	graph.free()
	print("   ✅ Liberación precisa de micro-voxeles y preservación de piezas validada")

func _test_get_part_at_voxel() -> void:
	print("\n[4] Verificando consultas espaciales get_part_at_voxel...")
	var graph: Node = VehicleGraphScript.new()

	var block := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(3, 0, 0), PartEnums.PartDirection.EAST, 0)
	var axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(3, 0, 0), PartEnums.PartDirection.EAST, 0)

	graph.add_part(block)
	graph.add_part(axle)

	# Voxeles del bloque
	assert(graph.get_part_at_voxel(Vector3i(3, 1, 0)) == block)
	assert(graph.get_part_at_voxel(Vector3i(3, -1, 0)) == block)
	# Voxeles del eje
	assert(graph.get_part_at_voxel(Vector3i(3, 0, 0)) == axle)
	assert(graph.get_part_at_voxel(Vector3i(2, 0, 0)) == axle)
	assert(graph.get_part_at_voxel(Vector3i(4, 0, 0)) == axle)
	# Voxel vacío adyacente
	assert(graph.get_part_at_voxel(Vector3i(3, 2, 0)) == null)
	assert(graph.get_part_at_voxel(Vector3i(10, 10, 10)) == null)

	graph.free()
	print("   ✅ get_part_at_voxel responde con precisión milimétrica O(1)")

func _test_connected_components_multi_voxel() -> void:
	print("\n[5] Verificando componentes conexas y adyacencia de micro-voxeles...")
	var graph: Node = VehicleGraphScript.new()

	# Bloque A en (0, 0, 0)
	var block_a := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(0, 0, 0), PartEnums.PartDirection.EAST, 0)
	# Bloque B en (3, 0, 0) tocando cara con Bloque A (en x=1 y x=2)
	var block_b := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(3, 0, 0), PartEnums.PartDirection.EAST, 0)
	# Eje que pasa a través del túnel de Bloque A
	var axle_a := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 0, 0), PartEnums.PartDirection.EAST, 0)
	# Bloque C en (15, 0, 15), isla completamente desconectada
	var block_c := PartConfig.make(PartEnums.PartType.PART_PIN_ROUND_2X1, Vector3i(15, 0, 15), PartEnums.PartDirection.EAST, 0)

	assert(graph.add_part(block_a))
	assert(graph.add_part(block_b))
	assert(graph.add_part(axle_a))
	assert(graph.add_part(block_c))

	assert(graph.part_count() == 4)

	var components: Array = graph.get_connected_components()
	assert(components.size() == 2, "Debe haber exactamente 2 componentes conexas (vehículo e isla), hubo: %d" % components.size())

	# La componente principal debe tener 3 piezas (block_a, block_b, axle_a)
	var main_comp: Array = components[0]
	assert(main_comp.size() == 3, "La componente principal debe tener 3 piezas, tuvo: %d" % main_comp.size())

	# La isla debe tener 1 pieza (block_c)
	var island_comp: Array = components[1]
	assert(island_comp.size() == 1, "La isla debe tener 1 pieza, tuvo: %d" % island_comp.size())
	assert(island_comp[0] == block_c, "La isla debe ser block_c")

	graph.free()
	print("   ✅ Componentes conexas detectadas correctamente con adyacencia multi-voxel")
