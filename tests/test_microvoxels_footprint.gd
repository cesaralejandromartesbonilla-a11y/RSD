## test_microvoxels_footprint.gd
## TDD Test para el Sistema de Micro-Voxeles (3x3x3) de RSD.
## Verifica:
## 1. Constantes de escala en PartData (SUBDIVISIONS, MICRO_CELL_SIZE).
## 2. Huella espacial (get_occupied_voxels) de bloque de chasis (24 voxeles, túnel libre).
## 3. Huella espacial de eje estándar y extendido (1x1 sección, longitud variable, colineal).
## 4. Huella espacial de engranaje (núcleo central 1x1x3 libre para eje pasante).

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")

func _init() -> void:
	print("\n=== RSD Micro-Voxels Footprint & Scale Tests ===\n")
	_test_constants()
	_test_chassis_block_footprint()
	_test_axle_footprint()
	_test_gear_footprint()
	_test_wheel_footprint()
	_test_coaxial_tunnel_fit()
	print("\n=== Todos los tests de micro-voxeles pasaron exitosamente ✅ ===\n")
	quit(0)

func _test_constants() -> void:
	print("[1] Verificando constantes de subdivisión y tamaño de micro-voxel en PartData...")
	assert(PartData.SUBDIVISIONS == 3, "PartData.SUBDIVISIONS debe ser 3")
	assert(is_equal_approx(PartData.MICRO_CELL_SIZE, 0.5 / 3.0), "PartData.MICRO_CELL_SIZE debe ser ~0.166667")
	print("   ✅ SUBDIVISIONS = %d, MICRO_CELL_SIZE = %f" % [PartData.SUBDIVISIONS, PartData.MICRO_CELL_SIZE])

func _test_chassis_block_footprint() -> void:
	print("\n[2] Verificando huella del bloque de chasis (PART_PIN_ROUND_2X1)...")
	# Bloque en origen orientado en EAST (+X)
	var block_east := PartConfig.make(
		PartEnums.PartType.PART_PIN_ROUND_2X1,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)
	var voxels_east: Array[Vector3i] = block_east.get_occupied_voxels()
	assert(voxels_east.size() == 24, "Bloque chasis debe ocupar exactamente 24 micro-voxeles (obtenidos: %d)" % voxels_east.size())

	# Túnel central a lo largo del eje primario EAST (+X): (-1,0,0), (0,0,0), (1,0,0) deben estar libres
	var tunnel_east: Array[Vector3i] = [
		Vector3i(-1, 0, 0),
		Vector3i(0, 0, 0),
		Vector3i(1, 0, 0),
	]
	for tv in tunnel_east:
		assert(not voxels_east.has(tv), "El voxel del túnel %s debe estar libre en bloque EAST" % tv)

	# Bloque en posición offset (3, 0, 0) orientado en NORTH (+Z)
	var block_north := PartConfig.make(
		PartEnums.PartType.PART_PIN_ROUND_2X1,
		Vector3i(3, 0, 0),
		PartEnums.PartDirection.NORTH,
		0
	)
	var voxels_north: Array[Vector3i] = block_north.get_occupied_voxels()
	assert(voxels_north.size() == 24, "Bloque chasis NORTH debe ocupar 24 micro-voxeles")
	var tunnel_north: Array[Vector3i] = [
		Vector3i(3, 0, -1),
		Vector3i(3, 0, 0),
		Vector3i(3, 0, 1),
	]
	for tv in tunnel_north:
		assert(not voxels_north.has(tv), "El voxel del túnel %s debe estar libre en bloque NORTH" % tv)

	print("   ✅ Bloque de chasis ocupa exactamente 24 voxeles dejando libre su túnel coaxial")

func _test_axle_footprint() -> void:
	print("\n[3] Verificando huella de ejes (PART_AXIS_1X4) estándar y extendido...")
	# Eje estándar de longitud 3 a lo largo de EAST (+X)
	var axle_std := PartConfig.make(
		PartEnums.PartType.PART_AXIS_1X4,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)
	assert(axle_std.length_in_voxels == 3, "Longitud por defecto debe ser 3")
	var voxels_axle_std: Array[Vector3i] = axle_std.get_occupied_voxels()
	assert(voxels_axle_std.size() == 3, "Eje estándar debe ocupar exactamente 3 micro-voxeles")
	var expected_std: Array[Vector3i] = [
		Vector3i(-1, 0, 0),
		Vector3i(0, 0, 0),
		Vector3i(1, 0, 0),
	]
	for ev in expected_std:
		assert(voxels_axle_std.has(ev), "Eje debe contener el voxel colineal %s" % ev)

	# Eje extendido de longitud 5 a lo largo de EAST (+X)
	var axle_ext := PartConfig.make(
		PartEnums.PartType.PART_AXIS_1X4,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)
	axle_ext.length_in_voxels = 5
	var voxels_axle_ext: Array[Vector3i] = axle_ext.get_occupied_voxels()
	assert(voxels_axle_ext.size() == 5, "Eje de 5 voxeles debe ocupar exactamente 5 micro-voxeles")
	var expected_ext: Array[Vector3i] = [
		Vector3i(-2, 0, 0),
		Vector3i(-1, 0, 0),
		Vector3i(0, 0, 0),
		Vector3i(1, 0, 0),
		Vector3i(2, 0, 0),
	]
	for ev in expected_ext:
		assert(voxels_axle_ext.has(ev), "Eje extendido debe contener el voxel %s" % ev)

	# Eje orientado en UP (+Y)
	var axle_up := PartConfig.make(
		PartEnums.PartType.PART_AXIS_1X4,
		Vector3i(0, 0, 0),
		PartEnums.PartDirection.UP,
		0
	)
	var voxels_up: Array[Vector3i] = axle_up.get_occupied_voxels()
	assert(voxels_up.size() == 3, "Eje UP debe ocupar 3 voxeles")
	var expected_up: Array[Vector3i] = [
		Vector3i(0, -1, 0),
		Vector3i(0, 0, 0),
		Vector3i(0, 1, 0),
	]
	for ev in expected_up:
		assert(voxels_up.has(ev), "Eje UP debe contener el voxel %s" % ev)

	print("   ✅ Ejes estándar (longitud 3) y extendido (longitud 5) colineales validados")

func _test_gear_footprint() -> void:
	print("\n[4] Verificando huella de engranaje (PART_GEAR_8)...")
	var gear := PartConfig.make(
		PartEnums.PartType.PART_GEAR_8,
		Vector3i(0, 0, 0),
		PartEnums.PartDirection.NORTH,
		0
	)
	var gear_voxels: Array[Vector3i] = gear.get_occupied_voxels()
	assert(gear_voxels.size() > 0, "Engranaje debe ocupar voxeles")

	# Núcleo pasante central 1x1x3 a lo largo del eje NORTH (+Z):
	var core_voxels: Array[Vector3i] = [
		Vector3i(0, 0, -1),
		Vector3i(0, 0, 0),
		Vector3i(0, 0, 1),
	]
	for cv in core_voxels:
		assert(not gear_voxels.has(cv), "El núcleo central del engranaje en %s debe estar libre (hollow bore)" % cv)

	print("   ✅ Engranaje deja libre su núcleo central coaxial 1x1x3 para el eje pasante")

func _test_wheel_footprint() -> void:
	print("\n[5] Verificando huella y orificio central pasante de rueda (PART_WHEEL_STREET_1)...")
	var wheel := PartConfig.make(
		PartEnums.PartType.PART_WHEEL_STREET_1,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)
	var wheel_voxels: Array[Vector3i] = wheel.get_occupied_voxels()
	assert(wheel_voxels.size() == 24, "Rueda debe ocupar 24 voxeles exteriores (obtenidos: %d)" % wheel_voxels.size())

	# Núcleo pasante central 1x1x3 a lo largo del eje EAST (+X) para meter el eje:
	var core_voxels: Array[Vector3i] = [
		Vector3i(-1, 0, 0),
		Vector3i(0, 0, 0),
		Vector3i(1, 0, 0),
	]
	for cv in core_voxels:
		assert(not wheel_voxels.has(cv), "El orificio central del buje de rueda en %s debe estar libre" % cv)

	# Probar inserción de un eje a través del orificio de la rueda
	var axle := PartConfig.make(
		PartEnums.PartType.PART_AXIS_1X4,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0,
		5
	)
	for av in axle.get_occupied_voxels():
		assert(not wheel_voxels.has(av), "El eje pasando por el orificio de la rueda no debe colisionar en %s" % av)

	print("   ✅ Rueda deja libre su orificio central 1x1x3 permitiendo insertar ejes sin colisión")

func _test_coaxial_tunnel_fit() -> void:
	print("\n[6] Verificando encaje coaxial de eje a través de bloque y engranaje...")
	var block := PartConfig.make(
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
	var block_voxels := block.get_occupied_voxels()
	var axle_voxels := axle.get_occupied_voxels()

	# Intersección debe ser vacía: cero solapamiento
	for av in axle_voxels:
		assert(not block_voxels.has(av), "El eje no debe solapar ningún voxel sólido del bloque: conflicto en %s" % av)

	# Eje de 5 voxeles atravesando bloque de 3 voxeles
	var long_axle := PartConfig.make(
		PartEnums.PartType.PART_AXIS_1X4,
		Vector3i.ZERO,
		PartEnums.PartDirection.EAST,
		0
	)
	long_axle.length_in_voxels = 5
	var long_axle_voxels := long_axle.get_occupied_voxels()
	for av in long_axle_voxels:
		assert(not block_voxels.has(av), "El eje de 5 voxeles no debe solapar con el bloque: conflicto en %s" % av)

	print("   ✅ Eje pasa libremente por el túnel del bloque sin ningún conflicto espacial")
