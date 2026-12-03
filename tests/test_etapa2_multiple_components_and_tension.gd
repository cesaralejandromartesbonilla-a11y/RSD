## test_etapa2_multiple_components_and_tension.gd
## TDD Test Suite para el MVP de la Etapa 2 de RSD:
##
## 1. Múltiples engranajes en un mismo eje (espesor 1 micro-voxel y apilado continuo).
## 2. Múltiples ruedas en un mismo eje (ruedas gemelas / dual wheels).
## 3. Montaje mixto (engranajes y ruedas coexistiendo en el mismo árbol).
## 4. Herramienta Extensor (ejes y vigas hasta 50 micro-voxeles; exclusión de ruedas y engranajes).
## 5. Simulación de Tensión Mecánica y Reparto de Par (T_engranaje = T_eje / N).

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const VehicleValidator = preload("res://core/vehicle_validator.gd")
const GearsAnalyzer = preload("res://core/gears_analyzer.gd")

func _init() -> void:
	print("\n=== RSD Etapa 2: Múltiples Componentes por Eje, Extensor y Tensión ===")

	_test_multiple_gears_on_same_axle()
	_test_dual_wheels_on_same_axle()
	_test_mixed_gear_and_wheel_shaft()
	_test_extender_tool_rules()
	_test_torque_distribution_and_tension()
	_test_gear_breakage_under_extreme_torque()

	print("\n=== Todos los tests de la Etapa 2 pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_multiple_gears_on_same_axle() -> void:
	print("\n[1] Verificando múltiples engranajes contiguos en el mismo eje (espesor 1 micro-voxel)...")
	var vg := VehicleGraphScript.new()

	# Chasis base en (0, 0, 0)
	var ch := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0), PartEnums.PartDirection.EAST)
	assert(vg.add_part(ch))

	# Eje de 15 micro-voxeles atravesando el chasis en EAST (se extiende de X=-7 a X=+7)
	var axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 0, 0), PartEnums.PartDirection.EAST, 0, 15)
	assert(vg.add_part(axle), "El eje debe colocarse atravesando el chasis")

	# Tres engranajes 8T contiguos en voxeles 2, 3, 4 (a lo largo del eje saliente)
	var g1 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(2, 0, 0), PartEnums.PartDirection.EAST)
	var g2 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(3, 0, 0), PartEnums.PartDirection.EAST)
	var g3 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(4, 0, 0), PartEnums.PartDirection.EAST)

	assert(vg.can_place_part(g1), "G1 en voxel 2 debe caber")
	assert(vg.add_part(g1))

	assert(vg.can_place_part(g2), "G2 en voxel 3 contiguo debe caber sin solapar con G1")
	assert(vg.add_part(g2))

	assert(vg.can_place_part(g3), "G3 en voxel 4 contiguo debe caber sin solapar con G2")
	assert(vg.add_part(g3))

	assert(vg.part_count() == 5, "Deben coexistir 5 piezas: chasis, eje y 3 engranajes")

	var report: VehicleValidator.ValidationReport = VehicleValidator.validate(vg)
	assert(report.unmounted_gears.is_empty(), "Los 3 engranajes deben estar debidamente montados en el eje")

	vg.free()
	print("   ✅ 3 engranajes contiguos (voxeles 2, 3, 4) coexisten en el mismo eje sin colisión")

func _test_dual_wheels_on_same_axle() -> void:
	print("\n[2] Verificando múltiples ruedas en el mismo eje (ruedas gemelas / dual wheels)...")
	var vg := VehicleGraphScript.new()

	var ch := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST)
	assert(vg.add_part(ch))

	# Eje largo de 15 micro-voxeles
	var axle := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST, 0, 15)
	assert(vg.add_part(axle))

	# Ruedas gemelas en el lado izquierdo (voxeles -3 y -6)
	var w_left_inner := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-3, 3, 0), PartEnums.PartDirection.EAST)
	var w_left_outer := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-6, 3, 0), PartEnums.PartDirection.EAST)

	# Ruedas gemelas en el lado derecho (voxeles 3 y 6)
	var w_right_inner := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 3, 0), PartEnums.PartDirection.EAST)
	var w_right_outer := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(6, 3, 0), PartEnums.PartDirection.EAST)

	assert(vg.add_part(w_left_inner))
	assert(vg.add_part(w_left_outer), "Rueda gemela exterior izquierda colocada")
	assert(vg.add_part(w_right_inner))
	assert(vg.add_part(w_right_outer), "Rueda gemela exterior derecha colocada")

	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 3, -3), PartEnums.PartDirection.NORTH)
	# Eje bisagra o conexión directa
	var all_cfg: Array[PartConfig] = [ch, axle, w_left_inner, w_left_outer, w_right_inner, w_right_outer]
	var wheels: Array[PartConfig] = [w_left_inner, w_left_outer, w_right_inner, w_right_outer]

	# Simular con motor en el eje
	var motor_ax := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 3, 0), PartEnums.PartDirection.EAST)
	var res := PowertrainSolver.solve([motor_ax, axle, w_left_inner, w_left_outer, w_right_inner, w_right_outer], wheels)
	assert(res.powered_wheel_indices.size() == 4, "Las 4 ruedas (gemelas) deben recibir tracción coaxial")
	assert(res.total_torque == 20.0, "Par entregado al tren cuádruple")

	vg.free()
	print("   ✅ Configuración de 4 ruedas gemelas (Dual Wheels) energizada y validada exitosamente")

func _test_mixed_gear_and_wheel_shaft() -> void:
	print("\n[3] Verificando montaje mixto (engranajes + ruedas) en un mismo árbol de transmisión...")
	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 3, -3), PartEnums.PartDirection.NORTH)
	var g_drive := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 3, 0), PartEnums.PartDirection.NORTH)

	# Eje receptor lateral en EAST con engranaje 24T en el centro (Z=3) y ruedas en extremos
	var axle_lat := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 3, 3), PartEnums.PartDirection.EAST, 0, 15)
	var g_center := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(0, 3, 3), PartEnums.PartDirection.EAST)
	var w_l := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-6, 3, 3), PartEnums.PartDirection.EAST)
	var w_r := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(6, 3, 3), PartEnums.PartDirection.EAST)

	var res := PowertrainSolver.solve([motor, g_drive, axle_lat, g_center], [w_l, w_r])
	assert(res.has_engine and res.powered_wheel_indices.size() == 2)
	assert(is_equal_approx(res.total_ratio, 3.0), "Reducción 3:1 de G8 a Gcenter")
	assert(is_equal_approx(res.total_torque, 60.0), "Par multiplicado x3 en las ruedas")
	print("   ✅ Montaje mixto (engranaje central receptor + ruedas extremas) funcional con ratio 3:1")

func _test_extender_tool_rules() -> void:
	print("\n[4] Verificando reglas del Extensor (máx 50 micro-voxeles, exclusión de ruedas y engranajes)...")
	# 1. Reglas de compatibilidad de tipos
	assert(PartData.is_extensible(PartEnums.PartType.PART_AXIS_1X4), "Eje es extensible")
	assert(PartData.is_extensible(PartEnums.PartType.PART_TURN_1X1X2), "Viga de chasis es extensible")
	assert(not PartData.is_extensible(PartEnums.PartType.PART_GEAR_8), "Engranaje 8T NO es extensible")
	assert(not PartData.is_extensible(PartEnums.PartType.PART_GEAR_40), "Engranaje 40T NO es extensible")
	assert(not PartData.is_extensible(PartEnums.PartType.PART_WHEEL_STREET_1), "Rueda NO es extensible")
	assert(not PartData.is_extensible(PartEnums.PartType.PART_MOTOR_ELECTRO_1), "Motor NO es extensible")

	# 2. Límite máximo estricto de 50 micro-voxeles
	var axle_50 := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i.ZERO, PartEnums.PartDirection.EAST, 0, 50)
	assert(axle_50.get_occupied_voxels().size() == 50, "Eje de 50 voxeles debe ocupar exactamente 50 micro-voxeles")

	var axle_over := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i.ZERO, PartEnums.PartDirection.EAST, 0, 80)
	assert(axle_over.get_occupied_voxels().size() == PartData.MAX_EXTENDED_LENGTH, "Eje que exceda 50 debe clampearse a 50")

	print("   ✅ Reglas del Extensor verificadas: límite 50 voxeles, compatibilidad exclusiva en ejes/vigas")

func _test_torque_distribution_and_tension() -> void:
	print("\n[5] Verificando Simulación de Tensión Mecánica y Reparto de Par (T / N)...")
	# Motor potente de combustión: torque de 120 Nm
	var motor_heavy := PartConfig.make(PartEnums.PartType.PART_MOTOR_COMBUSTION_1, Vector3i(0, 0, 0), PartEnums.PartDirection.NORTH)
	# Forzar par a 120 Nm para la prueba
	PartData.get_props(PartEnums.PartType.PART_MOTOR_COMBUSTION_1).torque_output = 120.0

	var axle_drive := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 0, 3), PartEnums.PartDirection.NORTH, 0, 7)
	var axle_driven := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(3, 0, 3), PartEnums.PartDirection.NORTH, 0, 7)

	# Caso A: Solo 1 engranaje 8T conectando ambos ejes (T_limit para 8T es 50 Nm)
	# Par transferido = 120 Nm > 50 Nm -> DEBE DETECTAR FATIGA / SOBRECARGA
	var g_single_1 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 3), PartEnums.PartDirection.NORTH)
	var g_single_2 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(3, 0, 3), PartEnums.PartDirection.NORTH)

	var res_single := PowertrainSolver.solve([motor_heavy, axle_drive, axle_driven, g_single_1, g_single_2], [])
	assert(res_single.is_overstressed, "Con 1 solo engranaje 8T, 120 Nm debe sobrecargar el piñón (límite 50 Nm)")
	assert(res_single.overstressed_gears.has(g_single_1), "g_single_1 debe estar en overstressed_gears")
	assert(res_single.gear_torques[g_single_1] == 120.0, "El engranaje único soporta el 100% del par (120 Nm)")
	print("   ✅ Caso A: Piñón único sobrecargado detectado (120 Nm > 50 Nm límite)")

	# Caso B: Reparto equitativo con 3 engranajes 8T en paralelo a lo largo del mismo eje
	# Par por engranaje = 120 Nm / 3 = 40 Nm <= 50 Nm -> SIN FATIGA / RESISTE EL PAR
	var g_triple_a1 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 2), PartEnums.PartDirection.NORTH)
	var g_triple_a2 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 3), PartEnums.PartDirection.NORTH)
	var g_triple_a3 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 4), PartEnums.PartDirection.NORTH)

	var g_triple_b1 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(3, 0, 2), PartEnums.PartDirection.NORTH)
	var g_triple_b2 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(3, 0, 3), PartEnums.PartDirection.NORTH)
	var g_triple_b3 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(3, 0, 4), PartEnums.PartDirection.NORTH)

	var all_triple: Array[PartConfig] = [
		motor_heavy, axle_drive, axle_driven,
		g_triple_a1, g_triple_a2, g_triple_a3,
		g_triple_b1, g_triple_b2, g_triple_b3
	]
	var res_triple := PowertrainSolver.solve(all_triple, [])
	assert(not res_triple.is_overstressed, "Con 3 engranajes en paralelo, el par se divide a 40 Nm <= 50 Nm (sin sobrecarga)")
	assert(res_triple.overstressed_gears.is_empty(), "Ningún engranaje debe estar sobrecargado")
	assert(is_equal_approx(res_triple.gear_torques[g_triple_a1], 40.0), "Cada engranaje soporta exactamente 40 Nm (120 / 3)")
	assert(is_equal_approx(res_triple.gear_torques[g_triple_a2], 40.0))
	assert(is_equal_approx(res_triple.gear_torques[g_triple_a3], 40.0))
	print("   ✅ Caso B: Reparto equitativo T/3 verificado con precisión (40 Nm por piñón, 0 roturas)")

	# Restaurar par original del motor de combustión
	PartData.get_props(PartEnums.PartType.PART_MOTOR_COMBUSTION_1).torque_output = 40.0

func _test_gear_breakage_under_extreme_torque() -> void:
	print("\n[6] Verificando rotura física en DriveController bajo 1,000 Nm y 2,000 Nm...")
	var DriveControllerScript = preload("res://driving/drive_controller.gd")
	var root := Node3D.new()
	var chassis := RigidBody3D.new()
	root.add_child(chassis)

	var motor := PartConfig.make(PartEnums.PartType.PART_MOTOR_COMBUSTION_1, Vector3i(0, 0, 0), PartEnums.PartDirection.NORTH)
	var axle1 := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 0, 3), PartEnums.PartDirection.NORTH, 0, 7)
	var axle2 := PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(3, 0, 3), PartEnums.PartDirection.NORTH, 0, 7)
	var g1 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 3), PartEnums.PartDirection.NORTH)
	var g2 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(3, 0, 3), PartEnums.PartDirection.NORTH)

	# 1. Configurar un par extremo de 1,000 Nm en el motor
	PartData.get_props(PartEnums.PartType.PART_MOTOR_COMBUSTION_1).torque_output = 1000.0
	var pt_res := PowertrainSolver.solve([motor, axle1, axle2, g1, g2], [])
	assert(pt_res.is_overstressed, "1000 Nm en un solo piñón 8T (límite 50 Nm) debe reportar sobretensión extrema")
	assert(pt_res.overstressed_gears.has(g1))

	# Simular un visual node para g1
	var visual_g1 := Node3D.new()
	visual_g1.name = "VisualG1"
	var rotator_g1 := Node3D.new()
	rotator_g1.name = "Rotator"
	visual_g1.add_child(rotator_g1)
	chassis.add_child(visual_g1)

	var rotators_list: Array[Dictionary] = [
		{ "node": rotator_g1, "speed_mult": 1.0, "config": g1, "visual": visual_g1 }
	]

	var ctrl := DriveControllerScript.new()
	root.add_child(ctrl)
	ctrl.setup(chassis, [], [], [], pt_res, rotators_list, true, false)

	# Simular rotura bajo 1,000 Nm
	ctrl._break_gear(g1, 1000.0, 50.0)

	assert(ctrl.is_transmission_broken, "La transmisión DEBE estar marcada como rota tras el sobrepar")
	assert(ctrl.current_torque == 0.0, "El par transmitido debe caer a 0.0 Nm")
	assert(ctrl.gear_ratio_display.contains("ROTURA"), "El HUD debe alertar rotura de transmisión")
	assert(ctrl.power_band_desc.contains("Cizallamiento"), "El HUD debe reportar rotura por cizallamiento")

	# Verificar que el engranaje roto se desprendió del chasis y ahora es un RigidBody3D en el mundo
	assert(visual_g1.get_parent() != chassis, "El engranaje roto DEBE haberse desprendido del chasis")
	var broken_gear_body: RigidBody3D = null
	for child in root.get_children():
		if child is RigidBody3D and child.name.begins_with("BrokenGear"):
			broken_gear_body = child as RigidBody3D
			break
	assert(broken_gear_body != null, "Debe existir un RigidBody3D independiente para el engranaje roto eyectado")
	print("   ✅ Rotura física bajo 1,000 Nm verificada: Desprendimiento, física y par 0 Nm")

	# 2. Probar con 2,000 Nm
	ctrl._break_gear(g1, 2000.0, 50.0)
	assert(ctrl.power_band_desc.contains("2000 Nm > 50 Nm"), "Debe reflejar 2000 Nm de rotura")
	print("   ✅ Rotura física bajo 2,000 Nm verificada con precisión")

	# Restaurar motor
	PartData.get_props(PartEnums.PartType.PART_MOTOR_COMBUSTION_1).torque_output = 40.0
	root.free()
