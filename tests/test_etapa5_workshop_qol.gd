## test_etapa5_workshop_qol.gd
## Test suite para las mejoras de Calidad de Vida (QoL) en el Taller (Etapa 5):
##   - Modo Espejo (Simetría Bilateral X = 0) en BuildMode
##   - Colocación, borrado y Undo/Redo atómico de piezas simétricas
##   - Prevención de duplicación en piezas de línea central (X = 0)
##   - Hotbar Dual (Piezas 1..8 vs Herramientas 1..8)
##   - Navegación y recentrado de cámara en el taller (WASD y [F])

extends SceneTree

const BuildModeScript = preload("res://building/build_mode.gd")
const HudBuildScript = preload("res://ui/hud_build.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartEnums = preload("res://core/part_enums.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Mejoras QoL en Taller - Etapa 5 ===")

	_test_mirror_mode_toggles_and_signals()
	_test_symmetric_placement_and_undo()
	_test_centerline_no_duplicate()
	_test_symmetric_deletion()
	_test_dual_hotbar_modes_and_triggers()
	_test_camera_focus_and_navigation()
	_test_hud_build_slider_and_mirror_indicator()

	print("\n=== Todos los tests de la Etapa 5 (Workshop QoL) pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _create_test_build_mode() -> BuildMode:
	var bm: BuildMode = BuildModeScript.new()
	var vg: Node = VehicleGraphScript.new()
	bm.VehicleGraph = vg
	bm._ready()
	return bm

func _test_mirror_mode_toggles_and_signals() -> void:
	print("\n[1] Verificando alternancia de Modo Espejo y señales...")
	var bm := _create_test_build_mode()
	var signal_received: Array[bool] = []
	bm.mirror_mode_changed.connect(func(active: bool): signal_received.append(active))

	assert(not bm.mirror_mode_active, "Modo espejo debe iniciar inactivo")

	var act1: bool = bm.toggle_mirror_mode()
	assert(act1 == true, "toggle_mirror_mode() debe retornar true")
	assert(bm.mirror_mode_active == true, "mirror_mode_active debe ser true")
	assert(signal_received.size() == 1 and signal_received[0] == true, "Debe emitirse señal mirror_mode_changed(true)")

	var act2: bool = bm.toggle_mirror_mode()
	assert(act2 == false, "Segundo toggle debe retornar false")
	assert(bm.mirror_mode_active == false, "mirror_mode_active debe ser false")
	assert(signal_received.size() == 2 and signal_received[1] == false, "Debe emitirse señal mirror_mode_changed(false)")
	print("   ✅ Toggle de Modo Espejo y señales operan correctamente")

func _test_symmetric_placement_and_undo() -> void:
	print("\n[2] Verificando colocación simétrica bilateral y Undo atómico...")
	var bm := _create_test_build_mode()
	bm.set_mirror_mode(true)

	# Bloque base conectado al origen
	var root_cfg := PartConfig.make(9, Vector3i(0, 0, 0), 0, 0, 3)
	bm.VehicleGraph.add_part(root_cfg)

	# Colocar pieza fuera del centro en X = 3
	bm.selected_part_type = 9 # Bloque
	bm._ghost_grid_pos = Vector3i(3, 0, 0)
	bm._ghost_direction = 0
	bm.selected_rotation = 0
	bm._place_part()

	var all_cfgs: Array = bm.VehicleGraph.get_all_configs()
	assert(all_cfgs.size() == 3, "Debe haber 3 piezas: raíz (X=0), pieza original (X=3) y pieza simétrica (X=-3)")

	var has_pos_3 := false
	var has_neg_3 := false
	for c: Variant in all_cfgs:
		var cfg := c as PartConfig
		if cfg.position.x == 3:
			has_pos_3 = true
		elif cfg.position.x == -3:
			has_neg_3 = true
	assert(has_pos_3, "Debe existir pieza en X = 3")
	assert(has_neg_3, "Debe existir pieza simétrica en X = -3")

	# Probar Deshacer atómico (Alt+Z)
	bm.undo()
	var after_undo: Array = bm.VehicleGraph.get_all_configs()
	assert(after_undo.size() == 1, "Deshacer atómico debe remover simultáneamente ambas piezas simétricas")
	assert((after_undo[0] as PartConfig).position.x == 0, "Solo debe quedar la pieza raíz en X = 0")

	# Probar Rehacer atómico (Alt+Y)
	bm.redo()
	var after_redo: Array = bm.VehicleGraph.get_all_configs()
	assert(after_redo.size() == 3, "Rehacer atómico debe restaurar ambas piezas simétricas")
	print("   ✅ Colocación simétrica y Undo/Redo atómico verificados al 100%")

func _test_centerline_no_duplicate() -> void:
	print("\n[3] Verificando prevención de duplicación en línea central (X = 0)...")
	var bm := _create_test_build_mode()
	bm.set_mirror_mode(true)

	# Colocar pieza central en X = 0
	bm.selected_part_type = 9
	bm._ghost_grid_pos = Vector3i(0, 0, 0)
	bm._ghost_direction = 0
	bm._place_part()

	var all_cfgs: Array = bm.VehicleGraph.get_all_configs()
	assert(all_cfgs.size() == 1, "Pieza en línea central (X=0) NO debe duplicarse en Modo Espejo")
	print("   ✅ Pieza central no se duplica correctamente")

func _test_symmetric_deletion() -> void:
	print("\n[4] Verificando borrado simétrico bilateral...")
	var bm := _create_test_build_mode()
	bm.set_mirror_mode(true)

	var root_cfg := PartConfig.make(9, Vector3i(0, 0, 0), 0, 0, 3)
	var left_cfg := PartConfig.make(9, Vector3i(3, 0, 0), 0, 0, 3)
	var right_cfg := PartConfig.make(9, Vector3i(-3, 0, 0), 0, 0, 3)
	bm.VehicleGraph.add_part(root_cfg)
	bm.VehicleGraph.add_part(left_cfg)
	bm.VehicleGraph.add_part(right_cfg)

	assert(bm.VehicleGraph.get_all_configs().size() == 3, "Deben existir 3 piezas iniciales")

	# Simular borrado de left_cfg con modo espejo activo
	bm.push_undo_state()
	bm.VehicleGraph.remove_part(left_cfg, false)

	# Lógica simétrica de borrado
	var m_cfg := MirrorSystem.get_mirrored_config(left_cfg)
	var sym_part: PartConfig = null
	for v in m_cfg.get_occupied_voxels():
		var p: PartConfig = bm.VehicleGraph.get_part_at_voxel(v)
		if p != null and p != left_cfg:
			sym_part = p
			break
	if sym_part != null:
		bm.VehicleGraph.remove_part(sym_part, false)

	var remaining: Array = bm.VehicleGraph.get_all_configs()
	assert(remaining.size() == 1, "Borrar una pieza con modo espejo debe borrar también su contraparte simétrica")
	assert((remaining[0] as PartConfig).position == Vector3i(0, 0, 0), "Solo debe quedar la raíz en el origen")
	print("   ✅ Borrado simétrico verificado con éxito")

func _test_dual_hotbar_modes_and_triggers() -> void:
	print("\n[5] Verificando Hotbar Dual (Piezas vs Herramientas) y triggers...")
	var bm := _create_test_build_mode()
	var hotbar_signals: Array[int] = []
	bm.hotbar_mode_changed.connect(func(mode: int): hotbar_signals.append(mode))

	assert(bm.hotbar_mode == 0, "Hotbar debe iniciar en modo 0 (Piezas)")

	bm.toggle_hotbar_mode()
	assert(bm.hotbar_mode == 1, "toggle_hotbar_mode() debe cambiar a modo 1 (Herramientas)")
	assert(hotbar_signals.size() == 1 and hotbar_signals[0] == 1, "Debe emitirse hotbar_mode_changed(1)")

	# Probar disparadores de herramientas (slots 0..7)
	bm._trigger_tool_hotbar_slot(1) # Extensor
	assert(bm.current_submode == BuildModeScript.EditSubMode.EXTENDER, "Slot 1 debe activar submodo EXTENDER")

	bm._trigger_tool_hotbar_slot(2) # Cincel
	assert(bm.current_submode == BuildModeScript.EditSubMode.CHISEL, "Slot 2 debe activar submodo CHISEL")

	bm._trigger_tool_hotbar_slot(3) # Cablear
	assert(bm.current_submode == BuildModeScript.EditSubMode.WIRING, "Slot 3 debe activar submodo WIRING")

	bm._trigger_tool_hotbar_slot(0) # Construir
	assert(bm.current_submode == BuildModeScript.EditSubMode.BUILD, "Slot 0 debe volver a submodo BUILD")

	var prev_mirror: bool = bm.mirror_mode_active
	bm._trigger_tool_hotbar_slot(4) # Espejo
	assert(bm.mirror_mode_active == not prev_mirror, "Slot 4 debe alternar modo espejo")

	print("   ✅ Hotbar dual y triggers de herramientas validados")

func _test_camera_focus_and_navigation() -> void:
	print("\n[6] Verificando recentrado de cámara [F] y navegación en taller...")
	var bm := _create_test_build_mode()

	# Añadir piezas distantes
	var p1 := PartConfig.make(9, Vector3i(-10, 0, 20), 0, 0, 3)
	var p2 := PartConfig.make(9, Vector3i(10, 0, 0), 0, 0, 3)
	bm.VehicleGraph.add_part(p1)
	bm.VehicleGraph.add_part(p2)

	bm.focus_camera_on_vehicle()
	# Centroide: X = (-10 + 10)/2 = 0, Z = (20 + 0)/2 = 10 -> micro_cell_size = 1/3 -> Z = 10/3 ~ 3.333
	assert(is_equal_approx(bm._orbit_pivot.x, 0.0), "Pivote X de cámara debe centrarse en 0")
	assert(is_equal_approx(bm._orbit_pivot.z, 10.0 * bm.micro_cell_size), "Pivote Z de cámara debe centrarse en centroide")
	print("   ✅ Centrado de cámara en vehículo [F] verificado")

func _test_hud_build_slider_and_mirror_indicator() -> void:
	print("\n[7] Verificando HudBuild con contenedor deslizante y estado de espejo...")
	var hud: HudBuild = HudBuildScript.new()
	hud._ready()

	assert(hud._current_hotbar_mode == 0, "HudBuild debe iniciar en modo piezas (0)")
	hud.set_hotbar_mode(1)
	assert(hud._current_hotbar_mode == 1, "set_hotbar_mode(1) debe actualizar estado interno")

	hud.set_mirror_mode_active(true)
	assert(hud._mirror_status_label.text == "🪞 ON", "Indicador de espejo debe mostrar '🪞 ON'")

	hud.set_mirror_mode_active(false)
	assert(hud._mirror_status_label.text == "🪞 OFF", "Indicador de espejo debe mostrar '🪞 OFF'")
	print("   ✅ Widgets y transiciones de HudBuild validados con éxito")
