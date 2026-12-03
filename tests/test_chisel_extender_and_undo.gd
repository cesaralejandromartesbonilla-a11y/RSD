## test_chisel_extender_and_undo.gd
## Test suite para el Modo Extensor / Cincel al 100% en todos los módulos y Deshacer/Rehacer (Alt+Z / Alt+Y).

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const BuildModeScript = preload("res://building/build_mode.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Extensor/Cincel 100% y Deshacer/Rehacer (Alt+Z / Alt+Y) ===")

	_test_axle_extender_and_chisel()
	_test_structure_extender_and_chisel()
	_test_gear_scaling_extender_and_chisel()
	_test_wheel_cycle_extender_and_chisel()
	_test_motor_scaling_extender_and_chisel()
	_test_undo_redo_stack()
	_test_submodes_and_ghost_materials()

	print("\n=== Todos los tests de Extensor/Cincel y Deshacer/Rehacer pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_axle_extender_and_chisel() -> void:
	print("\n[1] Verificando Extensor y Cincel en Ejes (1 a 50 micro-voxeles)...")
	var bm := BuildModeScript.new()

	var axle_3 := PartConfig.make(PartEnums.PartType.PART_AXIS_1X3, Vector3i(0, 0, 0), 0, 0, 3)

	# Extensor alarga el eje
	var ext_1 := bm._calculate_modified_config(axle_3, true)
	assert(ext_1 != null, "Extensor en eje debe generar configuración modificada")
	assert(ext_1.length_in_voxels == 4, "Extensor debe alargar longitud de 3 a 4 micro-voxeles")

	# Cincel acorta el eje
	var chs_1 := bm._calculate_modified_config(axle_3, false)
	assert(chs_1 != null, "Cincel en eje debe generar configuración modificada")
	assert(chs_1.length_in_voxels == 2, "Cincel debe acortar longitud de 3 a 2 micro-voxeles")

	# Límite superior: 50 micro-voxeles
	var axle_max := PartConfig.make(PartEnums.PartType.PART_AXIS_1X3, Vector3i(0, 0, 0), 0, 0, 50)
	var ext_max := bm._calculate_modified_config(axle_max, true)
	assert(ext_max == null, "Extensor en eje al máximo (50) debe retornar null")

	# Límite inferior: 1 micro-voxel
	var axle_min := PartConfig.make(PartEnums.PartType.PART_AXIS_1X3, Vector3i(0, 0, 0), 0, 0, 1)
	var chs_min := bm._calculate_modified_config(axle_min, false)
	assert(chs_min == null, "Cincel en eje al mínimo (1) debe retornar null")

	bm.free()
	print("   ✅ Extensor y Cincel en Ejes validados (rango 1..50 micro-voxeles)")

func _test_structure_extender_and_chisel() -> void:
	print("\n[2] Verificando Extensor y Cincel en Bloques y Vigas de Estructura...")
	var bm := BuildModeScript.new()

	var block := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0), 0, 0, 3)

	# Extensor alarga el bloque convirtiéndolo en viga extensible (+3 micro-voxeles)
	var beam_6 := bm._calculate_modified_config(block, true)
	assert(beam_6 != null, "Extensor en bloque debe retornar viga")
	assert(beam_6.length_in_voxels == 6, "Extensor debe aumentar viga a 6 micro-voxeles")

	var beam_9 := bm._calculate_modified_config(beam_6, true)
	assert(beam_9.length_in_voxels == 9, "Extensor debe aumentar viga a 9 micro-voxeles")

	# Cincel reduce la viga (-3 micro-voxeles)
	var chs_6 := bm._calculate_modified_config(beam_9, false)
	assert(chs_6.length_in_voxels == 6, "Cincel debe reducir viga de 9 a 6 micro-voxeles")

	var chs_3 := bm._calculate_modified_config(chs_6, false)
	assert(chs_3.length_in_voxels == 3, "Cincel debe reducir viga de 6 a 3 micro-voxeles")

	# Cincel en bloque mínimo (3 micro-voxeles) no reduce más
	var chs_min := bm._calculate_modified_config(chs_3, false)
	assert(chs_min == null, "Cincel en bloque mínimo (3) debe retornar null")

	bm.free()
	print("   ✅ Extensor y Cincel en Vigas de Chasis validados")

func _test_gear_scaling_extender_and_chisel() -> void:
	print("\n[3] Verificando Extensor y Cincel en Engranajes (8T <-> 16T <-> 24T <-> 32T <-> 40T)...")
	var bm := BuildModeScript.new()

	var g8 := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 0))

	# 8T -> 16T
	var g16 := bm._calculate_modified_config(g8, true)
	assert(g16.part_type == PartEnums.PartType.PART_GEAR_16, "Extensor en 8T debe escalar a 16T (306)")

	# 16T -> 24T
	var g24 := bm._calculate_modified_config(g16, true)
	assert(g24.part_type == PartEnums.PartType.PART_GEAR_24, "Extensor en 16T debe escalar a 24T (22)")

	# 24T -> 32T
	var g32 := bm._calculate_modified_config(g24, true)
	assert(g32.part_type == PartEnums.PartType.PART_GEAR_32, "Extensor en 24T debe escalar a 32T (307)")

	# 32T -> 40T
	var g40 := bm._calculate_modified_config(g32, true)
	assert(g40.part_type == PartEnums.PartType.PART_GEAR_40, "Extensor en 32T debe escalar a 40T (83)")

	# 40T al máximo
	var g_over := bm._calculate_modified_config(g40, true)
	assert(g_over == null, "Extensor en corona 40T debe retornar null")

	# Cincel reduce en sentido inverso
	var c32 := bm._calculate_modified_config(g40, false)
	assert(c32.part_type == PartEnums.PartType.PART_GEAR_32, "Cincel en 40T debe reducir a 32T")
	var c24 := bm._calculate_modified_config(c32, false)
	assert(c24.part_type == PartEnums.PartType.PART_GEAR_24, "Cincel en 32T debe reducir a 24T")
	var c16 := bm._calculate_modified_config(c24, false)
	assert(c16.part_type == PartEnums.PartType.PART_GEAR_16, "Cincel en 24T debe reducir a 16T")
	var c8 := bm._calculate_modified_config(c16, false)
	assert(c8.part_type == PartEnums.PartType.PART_GEAR_8, "Cincel en 16T debe reducir a 8T")

	var c_under := bm._calculate_modified_config(c8, false)
	assert(c_under == null, "Cincel en piñón 8T debe retornar null")

	bm.free()
	print("   ✅ Escala modular de engranajes validada en ambas direcciones")

func _test_wheel_cycle_extender_and_chisel() -> void:
	print("\n[4] Verificando Extensor y Cincel en Ruedas: Escala de Diámetro dentro de cada familia (S <-> M <-> L <-> XL)...")
	var bm := BuildModeScript.new()

	# Familia Street (26=S, 31=M, 32=L, 33=XL)
	var w_s := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(0, 0, 0))
	var w_m := bm._calculate_modified_config(w_s, true)
	assert(w_m != null and w_m.part_type == PartEnums.PartType.PART_WHEEL_STREET_2, "Street S -> Street M (31)")
	var w_l := bm._calculate_modified_config(w_m, true)
	assert(w_l != null and w_l.part_type == PartEnums.PartType.PART_WHEEL_STREET_3, "Street M -> Street L (32)")
	var w_xl := bm._calculate_modified_config(w_l, true)
	assert(w_xl != null and w_xl.part_type == PartEnums.PartType.PART_WHEEL_STREET_4, "Street L -> Street XL (33)")
	assert(bm._calculate_modified_config(w_xl, true) == null, "Street XL al máximo")

	# Cincel en Street XL -> L -> M -> S
	var ch_l := bm._calculate_modified_config(w_xl, false)
	assert(ch_l != null and ch_l.part_type == PartEnums.PartType.PART_WHEEL_STREET_3, "Cincel Street XL -> L")
	var ch_m := bm._calculate_modified_config(ch_l, false)
	assert(ch_m != null and ch_m.part_type == PartEnums.PartType.PART_WHEEL_STREET_2, "Cincel Street L -> M")
	var ch_s := bm._calculate_modified_config(ch_m, false)
	assert(ch_s != null and ch_s.part_type == PartEnums.PartType.PART_WHEEL_STREET_1, "Cincel Street M -> S")
	assert(bm._calculate_modified_config(ch_s, false) == null, "Street S al mínimo")

	# Familia Dirt / Off-Road (134=S, 49=M, 135=L)
	var wd_s := PartConfig.make(PartEnums.PartType.PART_WHEEL_DIRT_1, Vector3i(0, 0, 0))
	var wd_m := bm._calculate_modified_config(wd_s, true)
	assert(wd_m != null and wd_m.part_type == PartEnums.PartType.PART_WHEEL_DIRT_2, "Dirt S -> Dirt M (49)")
	var wd_l := bm._calculate_modified_config(wd_m, true)
	assert(wd_l != null and wd_l.part_type == PartEnums.PartType.PART_WHEEL_DIRT_3, "Dirt M -> Dirt L (135)")
	assert(bm._calculate_modified_config(wd_l, true) == null, "Dirt L al máximo")

	bm.free()
	print("   ✅ Escala de diámetro de ruedas por familia validada")

func _test_motor_scaling_extender_and_chisel() -> void:
	print("\n[5] Verificando Extensor y Cincel en Motores (Combustión y Eléctricos)...")
	var bm := BuildModeScript.new()

	# Motor Combustión 1 -> 2 -> 3 -> 4
	var m_comb1 := PartConfig.make(PartEnums.PartType.PART_MOTOR_COMBUSTION_1, Vector3i(0, 0, 0))
	var m_comb2 := bm._calculate_modified_config(m_comb1, true)
	assert(m_comb2.part_type == PartEnums.PartType.PART_MOTOR_COMBUSTION_2, "Combustión 1 -> Combustión 2 (59)")
	var m_comb3 := bm._calculate_modified_config(m_comb2, true)
	assert(m_comb3.part_type == PartEnums.PartType.PART_MOTOR_COMBUSTION_3, "Combustión 2 -> Combustión 3 (78)")
	var m_comb4 := bm._calculate_modified_config(m_comb3, true)
	assert(m_comb4.part_type == PartEnums.PartType.PART_MOTOR_COMBUSTION_4, "Combustión 3 -> Combustión 4 (112)")
	assert(bm._calculate_modified_config(m_comb4, true) == null, "Combustión 4 al máximo")

	# Motor Eléctrico 1 -> 2 -> 3 -> 4
	var m_el1 := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 0, 0))
	var m_el2 := bm._calculate_modified_config(m_el1, true)
	assert(m_el2.part_type == PartEnums.PartType.PART_MOTOR_ELECTRO_2, "Eléctrico 1 -> Eléctrico 2 (29)")
	var m_el3 := bm._calculate_modified_config(m_el2, true)
	assert(m_el3.part_type == PartEnums.PartType.PART_MOTOR_ELECTRO_3, "Eléctrico 2 -> Eléctrico 3 (30)")
	var m_el4 := bm._calculate_modified_config(m_el3, true)
	assert(m_el4.part_type == PartEnums.PartType.PART_MOTOR_ELECTRO_4, "Eléctrico 3 -> Eléctrico 4 (60)")
	assert(bm._calculate_modified_config(m_el4, true) == null, "Eléctrico 4 al máximo")

	bm.free()
	print("   ✅ Escala de potencias de motor validada")

func _test_undo_redo_stack() -> void:
	print("\n[6] Verificando Deshacer (Alt+Z) y Rehacer (Alt+Y) con snapshot del grafo...")
	var vg = VehicleGraphScript.new()

	var undo_stack: Array[Array] = []
	var redo_stack: Array[Array] = []

	# Estado inicial vacío
	assert(vg.get_all_configs().size() == 0)

	# 1. Colocar Pieza A (Chasis)
	undo_stack.append(vg.serialize_to_snapshot())
	var pA := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0))
	assert(vg.add_part(pA))
	assert(vg.get_all_configs().size() == 1)

	# 2. Colocar Pieza B (Eje len=3)
	undo_stack.append(vg.serialize_to_snapshot())
	var pB := PartConfig.make(PartEnums.PartType.PART_AXIS_1X3, Vector3i(0, 0, 3), 0, 0, 3)
	assert(vg.add_part(pB))
	assert(vg.get_all_configs().size() == 2)

	# 3. Modificar Pieza B (Extender eje a len=7)
	undo_stack.append(vg.serialize_to_snapshot())
	var pB_ext := PartConfig.make(PartEnums.PartType.PART_AXIS_1X3, Vector3i(0, 0, 3), 0, 0, 7)
	assert(vg.replace_part(pB, pB_ext))
	assert(vg.get_all_configs().size() == 2)
	assert(vg.get_part_at_voxel(Vector3i(0, 0, 3)).length_in_voxels == 7)

	# 4. Deshacer Modificación (Alt+Z)
	redo_stack.append(vg.serialize_to_snapshot())
	var snap1: Array = undo_stack.pop_back()
	vg.restore_from_snapshot(snap1)
	assert(vg.get_all_configs().size() == 2)
	assert(vg.get_part_at_voxel(Vector3i(0, 0, 3)).length_in_voxels == 3, "Deshacer debe restaurar len=3")

	# 5. Deshacer Colocación de Pieza B (Alt+Z)
	redo_stack.append(vg.serialize_to_snapshot())
	var snap2: Array = undo_stack.pop_back()
	vg.restore_from_snapshot(snap2)
	assert(vg.get_all_configs().size() == 1, "Deshacer debe dejar solo Pieza A")
	assert(vg.has_part(pA))

	# 6. Deshacer Colocación de Pieza A (Alt+Z)
	redo_stack.append(vg.serialize_to_snapshot())
	var snap3: Array = undo_stack.pop_back()
	vg.restore_from_snapshot(snap3)
	assert(vg.get_all_configs().size() == 0, "Deshacer debe dejar grafo vacío")

	# 7. Rehacer Pieza A (Alt+Y)
	undo_stack.append(vg.serialize_to_snapshot())
	var rsnap1: Array = redo_stack.pop_back()
	vg.restore_from_snapshot(rsnap1)
	assert(vg.get_all_configs().size() == 1, "Rehacer debe restaurar Pieza A")

	# 8. Rehacer Pieza B (Alt+Y)
	undo_stack.append(vg.serialize_to_snapshot())
	var rsnap2: Array = redo_stack.pop_back()
	vg.restore_from_snapshot(rsnap2)
	assert(vg.get_all_configs().size() == 2, "Rehacer debe restaurar Pieza B")
	assert(vg.get_part_at_voxel(Vector3i(0, 0, 3)).length_in_voxels == 3)

	# 9. Rehacer Modificación de Pieza B (Alt+Y)
	undo_stack.append(vg.serialize_to_snapshot())
	var rsnap3: Array = redo_stack.pop_back()
	vg.restore_from_snapshot(rsnap3)
	assert(vg.get_part_at_voxel(Vector3i(0, 0, 3)).length_in_voxels == 7, "Rehacer debe restaurar len=7")

	print("   ✅ Pila de Deshacer (Alt+Z) y Rehacer (Alt+Y) validada con éxito")

func _test_submodes_and_ghost_materials() -> void:
	print("\n[7] Verificando Submodos de Edición y Materiales de Ghost (Esmeralda / Ámbar)...")
	var bm := BuildModeScript.new()
	bm._build_ghost_mats()

	assert(bm._mat_extender != null, "Material extender no nulo")
	assert(bm._mat_chisel != null, "Material chisel no nulo")
	assert(bm._mat_extender.albedo_color.g > 0.8, "Extender color esmeralda/verde")
	assert(bm._mat_chisel.albedo_color.r > 0.8 and bm._mat_chisel.albedo_color.g > 0.4, "Chisel color ámbar/naranja")

	# Cambio secuencial de submodos con T (BUILD -> EXTENDER -> CHISEL -> WIRING -> BUILD)
	assert(bm.current_submode == BuildModeScript.EditSubMode.BUILD, "Submodo inicial debe ser BUILD")
	bm.cycle_submode()
	assert(bm.current_submode == BuildModeScript.EditSubMode.EXTENDER, "Submodo 1 debe ser EXTENDER")
	bm.cycle_submode()
	assert(bm.current_submode == BuildModeScript.EditSubMode.CHISEL, "Submodo 2 debe ser CHISEL")
	bm.cycle_submode()
	assert(bm.current_submode == BuildModeScript.EditSubMode.WIRING, "Submodo 3 debe ser WIRING")
	bm.cycle_submode()
	assert(bm.current_submode == BuildModeScript.EditSubMode.BUILD, "Submodo debe ciclar de vuelta a BUILD")

	bm.free()
	print("   ✅ Submodos y shaders translúcidos verificados")
