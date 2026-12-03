## test_mirror_system.gd
## Test suite para el Sistema de Simetría Bilateral (Modo Espejo) en el Taller - Etapa 5.

extends SceneTree

const MirrorSystem = preload("res://building/mirror_system.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartEnums = preload("res://core/part_enums.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Sistema de Simetría Bilateral (Modo Espejo - Etapa 5) ===")

	_test_mirror_directions_and_rotations()
	_test_mirror_piece_congruence()
	_test_centerline_detection()

	print("\n=== Todos los tests de Modo Espejo pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_mirror_directions_and_rotations() -> void:
	print("\n[1] Verificando reflexión de direcciones y rotaciones axiales...")
	# Direcciones
	assert(MirrorSystem.get_mirrored_direction(1) == 3, "EAST (1) debe reflejarse en WEST (3)")
	assert(MirrorSystem.get_mirrored_direction(3) == 1, "WEST (3) debe reflejarse en EAST (1)")
	assert(MirrorSystem.get_mirrored_direction(0) == 0, "NORTH (0) debe ser invariante")
	assert(MirrorSystem.get_mirrored_direction(2) == 2, "SOUTH (2) debe ser invariante")
	assert(MirrorSystem.get_mirrored_direction(4) == 4, "UP (4) debe ser invariante")
	assert(MirrorSystem.get_mirrored_direction(5) == 5, "DOWN (5) debe ser invariante")

	# Rotaciones axiales
	assert(MirrorSystem.get_mirrored_rotation(0) == 0, "Rotación 0 debe mantenerse 0")
	assert(MirrorSystem.get_mirrored_rotation(1) == 3, "Rotación 1 (90°) debe reflejarse en 3 (270°)")
	assert(MirrorSystem.get_mirrored_rotation(2) == 2, "Rotación 2 (180°) debe mantenerse 2")
	assert(MirrorSystem.get_mirrored_rotation(3) == 1, "Rotación 3 (270°) debe reflejarse en 1 (90°)")
	print("   ✅ Vectores y rotaciones reflejados matemáticamente con precisión")

func _test_mirror_piece_congruence() -> void:
	print("\n[2] Verificando congruencia geométrica de micro-voxeles reflejados...")
	var test_types: Array[int] = [
		PartEnums.PartType.PART_TURN_1X1X2,      # Bloque chasis
		PartEnums.PartType.PART_WHEEL_STREET_1,  # Rueda
		PartEnums.PartType.PART_GEAR_8,          # Engranaje
		PartEnums.PartType.PART_AXIS_1X4,        # Eje de 4 voxeles
		350,                                     # Plancha Aero 1x1
		351,                                     # Plancha Aero 1x2
		352                                      # Plancha Aero 2x2
	]

	for pt in test_types:
		var cfg := PartConfig.make(pt, Vector3i(3, 2, 4), 1, 1, 4)
		var m_cfg: PartConfig = MirrorSystem.get_mirrored_config(cfg)
		assert(m_cfg != null, "Debe generar configuración reflejada")

		var orig_voxels: Array[Vector3i] = cfg.get_occupied_voxels()
		var target_voxels: Array[Vector3i] = []
		for v in orig_voxels:
			target_voxels.append(Vector3i(-v.x, v.y, v.z))

		var m_voxels: Array[Vector3i] = m_cfg.get_occupied_voxels()
		target_voxels.sort()
		m_voxels.sort()

		assert(target_voxels == m_voxels, "Los voxeles ocupados por la pieza reflejada deben ser exactamente X -> -X para pieza %d" % pt)

	print("   ✅ Ocupación de micro-voxeles de todas las piezas reflejadas congruente al 100%")

func _test_centerline_detection() -> void:
	print("\n[3] Verificando detección de piezas en línea central (X = 0)...")
	# Bloque centrado en X = 0
	var center_block := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0), 0, 0)
	assert(MirrorSystem.is_centerline_piece(center_block), "Bloque en X=0 debe ser detectado como línea central")

	# Rueda en X = 3
	var side_wheel := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 0, 0), 1, 0)
	assert(not MirrorSystem.is_centerline_piece(side_wheel), "Pieza en X=3 no es línea central")

	print("   ✅ Detección de piezas centrales validada (evita duplicados)")
