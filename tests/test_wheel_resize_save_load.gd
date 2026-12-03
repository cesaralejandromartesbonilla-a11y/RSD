## test_wheel_resize_save_load.gd
## Test unitario y de regresión:
## Valida que los cambios de tamaño de ruedas (Extensor / Cincel) se persisten en .rsd
## y no revierten a ruedas pequeñas al guardar y cargar.
## Valida además que los cables de entrada (steer / throttle) se preservan tras el reemplazo.

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const PartData = preload("res://core/part_data.gd")
const PartEnums = preload("res://core/part_enums.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const BlueprintManager = preload("res://core/blueprint_manager.gd")
const BuildModeScript = preload("res://building/build_mode.gd")
const InputSystem = preload("res://core/input_system.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Wheel Resize Persistence & .rsd Save/Load ===")

	_test_wheel_extender_cycle_and_radius()
	_test_wheel_save_load_preserves_size()
	_test_wheel_chisel_save_load()
	_test_replace_part_preserves_wires()
	_test_from_file_string_with_explicit_length()

	print("\n=== Todos los tests de persistencia de ruedas pasaron exitosamente ✅ ===\n")
	quit(0)

func _test_wheel_extender_cycle_and_radius() -> void:
	print("\n[1] Verificando ciclo de Extensor en ruedas y cálculo de radio...")
	var bm := BuildModeScript.new()

	var w_s := PartConfig.make(26, Vector3i(3, 3, 0), 1, 0) # Street S
	assert(w_s.part_type == 26, "Tipo inicial Street S")
	assert(PartData.get_wheel_radius(w_s.part_type, w_s.length_in_voxels) == PartData.CELL_SIZE * 0.38, "Radio inicial S ~0.19m")

	# Extender -> M (31, len=2)
	var w_m := bm._calculate_modified_config(w_s, true)
	assert(w_m != null, "Extender debe retornar config modificada")
	assert(w_m.part_type == 31, "Extendido a Street M (31)")
	assert(w_m.length_in_voxels == 2, "Tier M debe ser length_in_voxels = 2")
	assert(PartData.get_wheel_radius(w_m.part_type, w_m.length_in_voxels) == PartData.CELL_SIZE * 0.50, "Radio M ~0.25m")

	# Extender -> L (32, len=3)
	var w_l := bm._calculate_modified_config(w_m, true)
	assert(w_l != null, "Extendido a Street L (32)")
	assert(w_l.part_type == 32, "Tipo Street L")
	assert(w_l.length_in_voxels == 3, "Tier L debe ser length_in_voxels = 3")
	assert(PartData.get_wheel_radius(w_l.part_type, w_l.length_in_voxels) == PartData.CELL_SIZE * 0.70, "Radio L ~0.35m")

	# Extender -> XL (33, len=4)
	var w_xl := bm._calculate_modified_config(w_l, true)
	assert(w_xl != null, "Extendido a Street XL (33)")
	assert(w_xl.part_type == 33, "Tipo Street XL")
	assert(w_xl.length_in_voxels == 4, "Tier XL debe ser length_in_voxels = 4")
	assert(PartData.get_wheel_radius(w_xl.part_type, w_xl.length_in_voxels) == PartData.CELL_SIZE * 0.90, "Radio XL ~0.45m")

	bm.free()
	print("   ✅ Ciclo de Extensor y radios físicos validados (S->M->L->XL)")

func _test_wheel_save_load_preserves_size() -> void:
	print("\n[2] Verificando que guardar y cargar un plano preserva ruedas XL...")
	var graph := VehicleGraphScript.new()

	var b1 := PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)
	var w_xl := PartConfig.make(33, Vector3i(3, 3, 0), 1, 0, 4) # Street XL
	assert(graph.add_part(b1))
	assert(graph.add_part(w_xl))

	var bp_name := "Test_Wheel_XL_Persistence"
	var save_ok: bool = BlueprintManager.save_blueprint(bp_name, graph)
	assert(save_ok, "Guardado de plano con rueda XL debe tener éxito")

	# Cargar en un grafo nuevo
	var graph_loaded := VehicleGraphScript.new()
	var load_ok: bool = BlueprintManager.load_blueprint(bp_name, graph_loaded)
	assert(load_ok, "Carga de plano debe tener éxito")

	var loaded_wheel: PartConfig = null
	for c in graph_loaded.get_all_configs():
		if PartData.is_wheel(c.part_type):
			loaded_wheel = c
			break
	assert(loaded_wheel != null, "Rueda cargada debe existir en (3, 3, 0)")
	assert(loaded_wheel.part_type == 33, "Rueda cargada DEBE ser Street XL (33), no puede revertir a 26!")
	assert(loaded_wheel.length_in_voxels == 4, "Rueda cargada DEBE tener length_in_voxels == 4")

	var loaded_r: float = PartData.get_wheel_radius(loaded_wheel.part_type, loaded_wheel.length_in_voxels)
	assert(loaded_r == PartData.CELL_SIZE * 0.90, "Radio de rueda cargada DEBE ser 0.45m (XL), no 0.19m!")
	print("   ✅ Rueda XL preservada tras guardar y cargar (Radio = %.2fm)" % loaded_r)

func _test_wheel_chisel_save_load() -> void:
	print("\n[3] Verificando que cincelar una rueda a M se preserva tras guardar y cargar...")
	var bm := BuildModeScript.new()
	var graph := VehicleGraphScript.new()

	var b1 := PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)
	var w_xl := PartConfig.make(33, Vector3i(3, 3, 0), 1, 0, 4)
	graph.add_part(b1)
	graph.add_part(w_xl)

	# Cincelar XL -> L
	var w_l := bm._calculate_modified_config(w_xl, false)
	assert(graph.replace_part(w_xl, w_l))

	# Cincelar L -> M
	var w_m := bm._calculate_modified_config(w_l, false)
	assert(graph.replace_part(w_l, w_m))
	assert(w_m.part_type == 31, "Cincelado a Street M (31)")

	var bp_name := "Test_Wheel_M_Chisel"
	assert(BlueprintManager.save_blueprint(bp_name, graph))

	var graph_loaded := VehicleGraphScript.new()
	assert(BlueprintManager.load_blueprint(bp_name, graph_loaded))

	var loaded_wheel: PartConfig = null
	for c in graph_loaded.get_all_configs():
		if PartData.is_wheel(c.part_type):
			loaded_wheel = c
			break
	assert(loaded_wheel != null)
	assert(loaded_wheel.part_type == 31, "Rueda cargada debe ser Street M (31)")
	var loaded_r: float = PartData.get_wheel_radius(loaded_wheel.part_type, loaded_wheel.length_in_voxels)
	assert(loaded_r == PartData.CELL_SIZE * 0.50, "Radio M = 0.25m")

	bm.free()
	print("   ✅ Rueda M cincelada preservada tras guardar y cargar (Radio = %.2fm)" % loaded_r)

func _test_replace_part_preserves_wires() -> void:
	print("\n[4] Verificando que replace_part() preserva cables asignados al redimensionar...")
	var graph := VehicleGraphScript.new()

	var b1 := PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)
	var w_s := PartConfig.make(26, Vector3i(3, 3, 0), 1, 0, 1)
	graph.add_part(b1)
	graph.add_part(w_s)

	# Conectar cable de dirección al buje de la rueda
	var wire := InputSystem.InputWire.new("steer", Vector3i(3, 3, 0), "steer", false, 1.0)
	graph.input_bus.add_wire(wire)
	assert(graph.input_bus.has_wire_for_port(Vector3i(3, 3, 0), "steer"), "Cable debe existir antes del replace")

	# Redimensionar rueda a XL
	var w_xl := PartConfig.make(33, Vector3i(3, 3, 0), 1, 0, 4)
	var ok_replace: bool = graph.replace_part(w_s, w_xl)
	assert(ok_replace, "replace_part debe tener éxito")

	# Verificar que el cable NO se perdió
	assert(graph.input_bus.has_wire_for_port(Vector3i(3, 3, 0), "steer"), "El cable steer DEBE preservarse tras replace_part!")

	# Guardar y cargar para verificar persistencia completa de cables con la rueda modificada
	var bp_name := "Test_Wheel_Wire_Preserved"
	assert(BlueprintManager.save_blueprint(bp_name, graph))

	var graph_loaded := VehicleGraphScript.new()
	assert(BlueprintManager.load_blueprint(bp_name, graph_loaded))
	assert(graph_loaded.input_bus.has_wire_for_port(Vector3i(3, 3, 0), "steer"), "El cable steer DEBE persistir tras load_blueprint!")

	print("   ✅ Cables de control preservados al redimensionar rueda y en .rsd")

func _test_from_file_string_with_explicit_length() -> void:
	print("\n[5] Verificando parsing de formato Screw Drivers (tipo 26 con longitud de tier)...")
	# En Screw Drivers, un plano puede contener "26_0_3_0_1_0_4" (tipo base 26 pero tier 4 XL)
	var cfg := PartConfig.from_file_string("26_0_3_0_1_0_4")
	assert(cfg != null, "from_file_string debe parsear")
	assert(cfg.part_type == 33, "Tier 4 en Street debe sincronizarse a tipo 33 (XL)")
	assert(cfg.length_in_voxels == 4, "length_in_voxels debe ser 4")
	assert(PartData.get_wheel_radius(cfg.part_type, cfg.length_in_voxels) == PartData.CELL_SIZE * 0.90, "Radio debe ser 0.45m")

	# Tier 2 M
	var cfg_m := PartConfig.from_file_string("26_0_3_0_1_0_2")
	assert(cfg_m.part_type == 31, "Tier 2 en Street debe sincronizarse a tipo 31 (M)")
	assert(cfg_m.length_in_voxels == 2, "length_in_voxels debe ser 2")
	assert(PartData.get_wheel_radius(cfg_m.part_type, cfg_m.length_in_voxels) == PartData.CELL_SIZE * 0.50, "Radio debe ser 0.25m")

	print("   ✅ Compatibilidad bidireccional con blueprints Screw Drivers validada")
