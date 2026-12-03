## test_blueprints.gd
## TDD Test para el sistema de guardado, carga y migración de planos (v1 -> v2 micro-voxeles).

extends SceneTree

const BlueprintManager = preload("res://core/blueprint_manager.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartData = preload("res://core/part_data.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")

func _init() -> void:
	print("\n=== RSD Blueprint Save, Load & Migration (v1 -> v2) Tests ===\n")

	_test_save_blueprint_v2()
	_test_load_legacy_v1_migration()
	_test_default_presets_v2()

	print("\n=== Todos los tests de Blueprints pasaron exitosamente ✅ ===\n")
	quit(0)

func _test_save_blueprint_v2() -> void:
	print("[1] Verificando guardado y carga de blueprint en format_version 2 (micro-voxeles)...")
	var graph = VehicleGraphScript.new()

	# Construir vehículo de prueba en coordenadas de micro-voxeles (múltiplos de 3 para bloques macro)
	var b1 := PartConfig.make(9,  Vector3i(0, 3, 0),  0, 0)
	var m1 := PartConfig.make(23, Vector3i(0, 3, 3),  1, 0)
	var w1 := PartConfig.make(26, Vector3i(-3, 3, 0), 1, 0)
	var w2 := PartConfig.make(26, Vector3i(3, 3, 0),  1, 0)

	assert(graph.add_part(b1), "Debe poder agregar b1")
	assert(graph.add_part(m1), "Debe poder agregar m1")
	assert(graph.add_part(w1), "Debe poder agregar w1")
	assert(graph.add_part(w2), "Debe poder agregar w2")
	assert(graph.part_count() == 4, "Debe tener 4 piezas en micro-voxeles")

	var bp_name := "Test_Vehiculo_V2"
	var save_ok: bool = BlueprintManager.save_blueprint(bp_name, graph)
	assert(save_ok, "El guardado de blueprint falló")

	# Verificar que el archivo guardado tiene format_version == 2
	var path := "%s/%s%s" % [BlueprintManager.BLUEPRINTS_DIR, bp_name, BlueprintManager.EXTENSION]
	var file := FileAccess.open(path, FileAccess.READ)
	assert(file != null, "El archivo guardado debe existir")
	var content := file.get_as_text()
	file.close()

	var json := JSON.new()
	assert(json.parse(content) == OK, "El archivo debe ser JSON válido")
	var dict := json.data as Dictionary
	assert(int(dict.get("format_version", 0)) == 2, "format_version debe ser 2 en blueprints nuevos")
	print("   ✅ format_version es 2 en el archivo guardado")

	# Listar y verificar metadatos
	var list: Array[BlueprintManager.BlueprintMeta] = BlueprintManager.list_blueprints()
	var found := false
	for meta in list:
		if meta.name == bp_name:
			found = true
			assert(meta.part_count == 4, "part_count debe ser 4")
			break
	assert(found, "El blueprint debe aparecer en la lista")

	# Cargar en grafo nuevo y verificar coordenadas micro-voxeles
	var graph_loaded = VehicleGraphScript.new()
	var load_ok: bool = BlueprintManager.load_blueprint(bp_name, graph_loaded)
	assert(load_ok, "La carga del blueprint falló")
	assert(graph_loaded.part_count() == 4, "El vehículo cargado debe tener 4 piezas")
	# (0, 3, 0) es el túnel pasante libre del bloque 9; (0, 4, 0) es su voxel sólido superior
	assert(graph_loaded.get_part_at_voxel(Vector3i(0, 4, 0)) != null, "Debe haber pieza en micro-voxel sólido (0, 4, 0)")
	assert(graph_loaded.get_part_at_voxel(Vector3i(0, 4, 3)) != null, "Debe haber pieza en micro-voxel sólido (0, 4, 3)")

	# Limpiar
	BlueprintManager.delete_blueprint(bp_name)
	graph.free()
	graph_loaded.free()
	print("   ✅ Guardado y carga de v2 verificado exitosamente")

func _test_load_legacy_v1_migration() -> void:
	print("\n[2] Verificando migración automática de plano legado format_version 1...")
	# Crear manualmente un archivo blueprint en format_version 1 con coordenadas macro
	var legacy_name := "Test_Legacy_V1"
	BlueprintManager.ensure_dir()
	var legacy_path := "%s/%s%s" % [BlueprintManager.BLUEPRINTS_DIR, legacy_name, BlueprintManager.EXTENSION]

	var legacy_data := {
		"format_version": 1,
		"name": legacy_name,
		"timestamp": 123456789,
		"part_count": 4,
		"total_weight": 6.0,
		"gear_ratio": 1.0,
		"powertrain_summary": "Directa 1.0:1",
		# Coordenadas en macro-celdas: (0, 1, 0), (0, 1, 1), (-1, 1, 0), (1, 1, 0)
		"blueprint_string": "9_0_1_0_0_0\n23_0_1_1_1_0\n26_-1_1_0_1_0\n26_1_1_0_1_0"
	}

	var file := FileAccess.open(legacy_path, FileAccess.WRITE)
	assert(file != null, "Debe poder escribir archivo legacy")
	file.store_string(JSON.stringify(legacy_data, "  "))
	file.close()

	# Cargar a través de BlueprintManager
	var graph = VehicleGraphScript.new()
	var load_ok: bool = BlueprintManager.load_blueprint(legacy_name, graph)
	assert(load_ok, "load_blueprint de plano v1 debe tener éxito con migración")

	# Verificar que todas las 4 piezas se cargaron (sin rechazo por colisión macro)
	assert(graph.part_count() == 4, "Las 4 piezas deben cargarse escaladas a micro-voxeles (obtenidas: %d)" % graph.part_count())

	# Verificar que las coordenadas se multiplicaron por PartData.SUBDIVISIONS (3)
	var configs := graph.get_all_configs()
	var found_b1 := false
	var found_m1 := false
	var found_w1 := false
	var found_w2 := false

	for c_raw in configs:
		var c := c_raw as PartConfig
		if c.part_type == 9 and c.position == Vector3i(0, 3, 0):
			found_b1 = true
		elif c.part_type == 23 and c.position == Vector3i(0, 3, 3):
			found_m1 = true
		elif c.part_type == 26 and c.position == Vector3i(-3, 3, 0):
			found_w1 = true
		elif c.part_type == 26 and c.position == Vector3i(3, 3, 0):
			found_w2 = true

	assert(found_b1, "Pieza 9 debe migrar a (0, 3, 0)")
	assert(found_m1, "Pieza 23 debe migrar a (0, 3, 3)")
	assert(found_w1, "Pieza 26 debe migrar a (-3, 3, 0)")
	assert(found_w2, "Pieza 26 debe migrar a (3, 3, 0)")

	# Verificar que el mapa de ocupación de micro-voxeles está correctamente poblado
	assert(graph.get_part_at_voxel(Vector3i(0, 4, 0)) != null, "Ocupación de micro-voxel en (0, 4, 0) debe existir")
	assert(graph.get_part_at_voxel(Vector3i(0, 4, 3)) != null, "Ocupación de micro-voxel en (0, 4, 3) debe existir")

	# Limpiar
	BlueprintManager.delete_blueprint(legacy_name)
	graph.free()
	print("   ✅ Migración v1 -> v2 (pos * 3) verificada con ocupación multi-voxel completa")

func _test_default_presets_v2() -> void:
	print("\n[3] Verificando presets por defecto en format_version 2...")
	BlueprintManager.install_default_presets_if_needed()

	var presets := [
		"01_Coche_Basico",
		"02_Kart_Reduccion_3_1",
		"03_Supercar_Overdrive"
	]

	for p_name in presets:
		var path := "%s/%s%s" % [BlueprintManager.BLUEPRINTS_DIR, p_name, BlueprintManager.EXTENSION]
		assert(FileAccess.file_exists(path), "Preset %s debe existir" % p_name)

		var file := FileAccess.open(path, FileAccess.READ)
		var text := file.get_as_text()
		file.close()

		var json := JSON.new()
		assert(json.parse(text) == OK, "Preset %s debe ser JSON válido" % p_name)
		var d := json.data as Dictionary
		assert(int(d.get("format_version", 0)) == 2, "Preset %s debe tener format_version 2" % p_name)

		# Cargar en un grafo y verificar integridad
		var graph = VehicleGraphScript.new()
		var ok: bool = BlueprintManager.load_blueprint(p_name, graph)
		assert(ok, "Preset %s debe cargar exitosamente en VehicleGraph" % p_name)
		assert(graph.part_count() > 0, "Preset %s debe tener piezas" % p_name)

		# Resolver tren motriz
		var configs := graph.get_all_configs()
		var wheels: Array[PartConfig] = []
		var typed: Array[PartConfig] = []
		for c_raw in configs:
			var cfg := c_raw as PartConfig
			typed.append(cfg)
			if PartData.is_wheel(cfg.part_type):
				wheels.append(cfg)

		var pt := PowertrainSolver.solve(typed, wheels)
		assert(pt.has_engine, "Preset %s debe tener motor funcional" % p_name)
		assert(pt.powered_wheel_indices.size() > 0, "Preset %s debe tener ruedas energizadas" % p_name)
		print("   ✅ Preset '%s' cargado: %d piezas, ratio=%.2f, transmisión=%s" % [
			p_name, graph.part_count(), pt.total_ratio, pt.powertrain_summary
		])
		graph.free()

	print("   ✅ Todos los presets por defecto en v2 son válidos y conducibles")
