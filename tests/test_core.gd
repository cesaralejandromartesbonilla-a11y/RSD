## test_core.gd
## Tests básicos del sistema de datos. Ejecutar como script en Godot.
## Verifica: serialización de PartConfig, hash, grafo de conectividad.

extends SceneTree

func _init() -> void:
	print("\n=== RSD Core Tests ===\n")
	_test_part_config()
	_test_vehicle_graph()
	_test_gears()
	print("\n=== Todos los tests pasaron ✅ ===\n")
	quit()

func _test_part_config() -> void:
	print("[1] PartConfig serialización y hash")

	var cfg := PartConfig.make(21, Vector3i(1, 0, 2), 0, 0)
	var s: String = cfg.to_file_string()
	assert(s == "21_1_0_2_0_0", "to_file_string falló: %s" % s)

	var cfg2 := PartConfig.from_file_string(s)
	assert(cfg2 != null, "from_file_string retornó null")
	assert(cfg.equals(cfg2), "Round-trip fallido")

	var h1: int = cfg.compute_hash()
	var cfg3 := PartConfig.make(21, Vector3i(2, 0, 2), 0, 0)
	var h2: int = cfg3.compute_hash()
	assert(h1 != h2, "Hash colisionó para posiciones distintas")

	print("   ✅ to_file_string: '%s'" % s)
	print("   ✅ round-trip OK")
	print("   ✅ hashes únicos por posición")

func _test_vehicle_graph() -> void:
	print("\n[2] VehicleGraph — add/remove/validez")

	var graph: Node = load("res://core/vehicle_graph.gd").new()

	var root_cfg := PartConfig.make(9, Vector3i(0, 0, 0))
	var ok: bool = graph.add_part(root_cfg)
	assert(ok, "add_part raíz falló")
	assert(graph.is_valid(), "Grafo inválido después de agregar raíz")
	assert(graph.part_count() == 1, "Conteo incorrecto")

	var p2 := PartConfig.make(21, Vector3i(3, 0, 0))
	graph.add_part(p2)
	assert(graph.part_count() == 2)

	# Pieza isla (posición alejada — no adyacente a root ni p2)
	var p3 := PartConfig.make(21, Vector3i(15, 0, 15))
	graph.add_part(p3)
	assert(graph.part_count() == 3, "Debería tener 3 piezas antes de remover")

	# structural_check=false (por defecto): borrar p2 NO elimina la isla p3
	graph.remove_part(p2)
	assert(graph.part_count() == 2,
		"Sin structural_check: isla debe quedarse. Piezas: %d" % graph.part_count())

	# Verificar que get_connected_components detecta 2 islas independientes
	var islands: Array = graph.get_connected_components()
	assert(islands.size() == 2, "Debería haber 2 islas independientes, hubo: %d" % islands.size())

	# structural_check=true: limpieza forzada de islas si se solicita
	var p_link := PartConfig.make(21, Vector3i(3, 0, 0))
	graph.add_part(p_link)
	# Al remover p_link con structural_check=true, la isla p3 queda desconectada y se poda
	graph.remove_part(p_link, true)
	assert(graph.part_count() == 1,
		"Con structural_check: cleanup de islas falló. Piezas: %d" % graph.part_count())

	# Blueprint round-trip
	graph.add_part(PartConfig.make(21, Vector3i(3, 0, 0)))
	graph.add_part(PartConfig.make(22, Vector3i(6, 0, 0)))
	var bp: String = graph.to_blueprint_string()
	var graph2: Node = load("res://core/vehicle_graph.gd").new()
	var loaded: bool = graph2.from_blueprint_string(bp)
	assert(loaded, "from_blueprint_string falló")
	assert(graph2.part_count() == graph.part_count(),
		"Blueprint round-trip: %d vs %d" % [graph2.part_count(), graph.part_count()])

	print("   ✅ add/remove OK")
	print("   ✅ cleanup de islas OK")
	print("   ✅ blueprint round-trip OK")
	print("   ✅ peso total: %.2f kg" % graph.total_weight)

	graph.free()
	graph2.free()

func _test_gears() -> void:
	print("\n[3] GearsAnalyzer — reglas de engranado en micro-voxeles")

	var g8  := PartConfig.make(21, Vector3i(0, 0, 0), 0, 0)
	var g24 := PartConfig.make(22, Vector3i(6, 0, 0), 0, 0)
	assert(GearsAnalyzer.can_mesh(g8, g24),
		"Gear8 y Gear24 deberían engranar a distancia 6 micro-voxeles")

	var g8b := PartConfig.make(21, Vector3i(3, 0, 0), 0, 0)
	assert(GearsAnalyzer.can_mesh(g8, g8b),
		"Gear8 y Gear8 deberían engranar a distancia 3 micro-voxeles")

	var g8c := PartConfig.make(21, Vector3i(5, 0, 0), 0, 0)
	assert(not GearsAnalyzer.can_mesh(g8, g8c),
		"Gear8 y Gear8 NO deberían engranar a distancia 5 micro-voxeles")

	print("   ✅ Gear8 ↔ Gear24 a distancia 6 micro-voxeles: engranan")
	print("   ✅ Gear8 ↔ Gear8 a distancia 3 micro-voxeles: engranan")
	print("   ✅ Gear8 ↔ Gear8 a distancia 5 micro-voxeles: no engranan")
