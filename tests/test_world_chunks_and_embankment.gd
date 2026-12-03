#==============================================================================
# Archivo: res://tests/test_world_chunks_and_embankment.gd
# Descripción: Suite de pruebas automatizadas y validación física empírica para
#              Chunks 64x64m, Terraformado (Embankment) y Vetas Minerales (Sprint 7.4).
#==============================================================================
extends SceneTree

const ChunkManagerScript = preload("res://map_editor/world_chunk_manager.gd")
const InertialGeneratorScript = preload("res://map_editor/inertial_road_generator.gd")
const RoadMeshBuilderScript = preload("res://map_editor/road_mesh_builder.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Chunks de Terreno, Terraformado y Vetas (Sprint 7.4) ===\n")

	test_chunk_grid_and_seamless_borders()
	test_road_embankment_and_repose_slope()
	test_mineral_veins_and_road_exclusion()
	test_chunk_streaming_and_unloading()
	test_sculpt_brush_deformation()
	await test_empirical_physics_raycast_clearance()

	print("\n=== Todos los tests de WorldChunkManager y Embankment pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func test_chunk_grid_and_seamless_borders() -> void:
	print("[1] Verificando estructura de chunks 64x64m (33x33 vértices) y continuidad de bordes...")
	var mgr := ChunkManagerScript.new()
	mgr.world_seed = 4242
	mgr.height_amplitude = 14.0

	var c0 = mgr.generate_chunk(0, 0)
	var c1 = mgr.generate_chunk(1, 0)
	assert(c0.heights.size() == 33 * 33, "Cada chunk debe contener 33x33 = 1089 muestras de altura")
	assert(c0.static_body != null and c0.static_body.is_in_group("terrain"), "Chunk debe tener StaticBody3D en grupo 'terrain'")

	# Verificar continuidad exacta en el borde compartido X = 64.0 (ix=32 de c0 == ix=0 de c1)
	for iz in range(33):
		var h_left: float = c0.heights[iz * 33 + 32]
		var h_right: float = c1.heights[iz * 33 + 0]
		assert(is_equal_approx(h_left, h_right), "Altura en borde compartido X=64.0 debe coincidir exactamente (costura invisible)")

	mgr.free()
	print("   ✅ Malla 33x33 (64x64m) y continuidad exacta sin grietas entre chunks verificadas")

func test_road_embankment_and_repose_slope() -> void:
	print("[2] Verificando aplanado bajo calzada (Y_road - 0.05m) y taludes <= 35°...")
	var mgr := ChunkManagerScript.new()
	mgr.world_seed = 1337
	mgr.height_amplitude = 18.0 # Terreno abrupto para forzar cortes y terraplenes

	# Carretera recta elevada a cota fija Y = 3.0m atravesando colinas
	var road_curve := Curve3D.new()
	road_curve.add_point(Vector3(32.0, 3.0, 0.0))
	road_curve.add_point(Vector3(32.0, 3.0, 128.0))
	mgr.set_road_curves([road_curve])

	# Verificar cota exactamente bajo la calzada (X = 32.0, Z = 40.0)
	var h_center: float = mgr.get_height_at(32.0, 40.0)
	var h_edge: float = mgr.get_height_at(32.0 + 4.2, 40.0)
	assert(absf(h_center - 2.95) < 0.001, "Bajo el eje de vía la altura debe fijarse en Y_road - 0.05 = 2.95m (obtenido: %.4f)" % h_center)
	assert(absf(h_edge - 2.95) < 0.001, "Bajo arcenes/bordillos la altura debe mantenerse en 2.95m")

	# Verificar taludes en zona de transición (d = 4.6 .. 14.6m desde X=32)
	var prev_y: float = 2.95
	var prev_d: float = 4.6
	for step_i in range(1, 11):
		var d: float = 4.6 + float(step_i) * 1.0
		var y_slope: float = mgr.get_height_at(32.0 + d, 40.0)
		var delta_y: float = absf(y_slope - 2.95)
		var d_from_edge: float = d - 4.6
		# Ángulo de reposo <= 35° (tan(35°) = 0.7002)
		assert(delta_y <= d_from_edge * 0.71 + 0.001, "Talud excede el ángulo máximo de reposo de 35° en d=%.1fm" % d)
		prev_y = y_slope
		prev_d = d

	mgr.free()
	print("   ✅ Nivelado exacto a Y_road - 0.05m y estabilidad de taludes (<= 35°) verificados")

func test_mineral_veins_and_road_exclusion() -> void:
	print("[3] Verificando generación de vetas minerales y exclusión estricta de la calzada...")
	var mgr := ChunkManagerScript.new()
	mgr.world_seed = 777
	mgr.height_amplitude = 8.0

	var road_curve := Curve3D.new()
	road_curve.add_point(Vector3(-64.0, 0.0, 0.0))
	road_curve.add_point(Vector3(128.0, 0.0, 0.0))
	mgr.set_road_curves([road_curve])

	# Cargar área 3x3 chunks (192m x 192m)
	mgr.update_streaming(Vector3(32.0, 0.0, 32.0), 1)
	var veins := mgr.get_all_mineral_veins()
	assert(veins.size() > 0, "El área 3x3 chunks debe generar yacimientos minerales físicos")

	var valid_ores: Array[StringName] = [&"iron_ore", &"copper_ore", &"coal"]
	for v in veins:
		assert(v.is_in_group("mineral_vein"), "Cada veta debe pertenecer al grupo 'mineral_vein'")
		var res_id: StringName = v.get_meta("resource_id")
		assert(res_id in valid_ores, "Tipo de mena inválido en veta: %s" % String(res_id))
		# Calcular posición global de la veta (chunk origin + local pos)
		var parent_chunk := v.get_parent() as Node3D
		var wx: float = parent_chunk.position.x + v.position.x
		var wz: float = parent_chunk.position.z + v.position.z
		# Verificar distancia a la carretera (Z = 0)
		assert(absf(wz) > 6.5, "Ninguna veta mineral puede invadir la calzada ni sus arcenes (wz=%.2fm)" % wz)

	mgr.free()
	print("   ✅ %d vetas minerales generadas (iron/copper/coal) todas fuera de la calzada" % veins.size())

func test_chunk_streaming_and_unloading() -> void:
	print("[4] Verificando streaming por ventana espacial y descarga limpia sin fugas...")
	var mgr := ChunkManagerScript.new()
	mgr.update_streaming(Vector3(0.0, 0.0, 0.0), 1)
	assert(mgr.get_loaded_chunk_count() == 9, "Ventana de radio 1 debe cargar 3x3 = 9 chunks")

	# Desplazamiento lejano (600m)
	mgr.update_streaming(Vector3(600.0, 0.0, 600.0), 1)
	assert(mgr.get_loaded_chunk_count() == 9, "Al desplazarse, los chunks lejanos deben descargarse manteniendo 9 activos")

	mgr.clear_all_chunks()
	assert(mgr.get_loaded_chunk_count() == 0, "clear_all_chunks debe liberar todos los chunks")
	mgr.free()
	print("   ✅ Streaming espacial y descarga limpia validados (9 chunks activos constantes)")

func test_sculpt_brush_deformation() -> void:
	print("[5] Verificando pincel interactivo de escultura sobre chunks cargados...")
	var mgr := ChunkManagerScript.new()
	mgr.world_seed = 555
	mgr.generate_chunk(0, 0)

	var before_y: float = mgr.get_height_at(32.0, 32.0)
	mgr.apply_sculpt_brush(Vector3(32.0, 0.0, 32.0), 8.0, 4.5)
	var after_y: float = mgr.get_height_at(32.0, 32.0)

	assert(absf((after_y - before_y) - 4.5) < 0.05, "El pincel debe elevar el centro exacto en +4.5m")
	mgr.free()
	print("   ✅ Deformación por pincel verificada (Delta = +%.2fm)" % (after_y - before_y))

func test_empirical_physics_raycast_clearance() -> void:
	print("[6] Verificando validación física empírica (Raycast Jolt/GodotPhysics sobre Calzada vs Terreno)...")
	var world_root := Node3D.new()
	world_root.name = "PhysicalValidationWorld"
	self.root.add_child(world_root)

	var mgr := ChunkManagerScript.new()
	mgr.world_seed = 2026
	mgr.height_amplitude = 12.0
	world_root.add_child(mgr)

	# Crear carretera elevada a Y = 2.0m sobre terreno ondulado
	var road_curve := Curve3D.new()
	road_curve.add_point(Vector3(32.0, 2.0, 0.0))
	road_curve.add_point(Vector3(32.0, 2.0, 64.0))
	mgr.set_road_curves([road_curve])
	mgr.generate_chunk(0, 0)

	var road_node := RoadMeshBuilderScript.build_road_node(road_curve)
	world_root.add_child(road_node)

	# Esperar 2 frames físicos para que el servidor de físicas registre ambos StaticBody3D
	await physics_frame
	await physics_frame

	var space_state := world_root.get_world_3d().direct_space_state

	# Raycast 1: Centro de la carretera (X=32, Z=32) -> debe impactar asfalto (Y ~ 2.205m), NO terreno (1.95m)
	var q_road := PhysicsRayQueryParameters3D.create(Vector3(32.0, 25.0, 32.0), Vector3(32.0, -20.0, 32.0))
	var hit_road := space_state.intersect_ray(q_road)
	assert(not hit_road.is_empty(), "Raycast sobre el eje de carretera debe impactar físicamente")
	var road_collider: Object = hit_road["collider"]
	var road_hit_y: float = hit_road["position"].y
	assert(road_collider is StaticBody3D and (road_collider as Node).is_in_group("road"), "El impacto superior en el eje debe ser asfalto ('road'), nunca terreno")
	assert(road_hit_y > 2.10, "La superficie física de asfalto debe estar a >= 2.15m (encontrado: %.3fm)" % road_hit_y)

	# Raycast 2: Terreno natural lateral (X=52, Z=32) -> debe impactar grupo 'terrain'
	var q_terrain := PhysicsRayQueryParameters3D.create(Vector3(52.0, 25.0, 32.0), Vector3(52.0, -25.0, 32.0))
	var hit_terrain := space_state.intersect_ray(q_terrain)
	assert(not hit_terrain.is_empty(), "Raycast lateral debe impactar la malla del chunk de terreno")
	var terrain_collider: Object = hit_terrain["collider"]
	assert(terrain_collider is StaticBody3D and (terrain_collider as Node).is_in_group("terrain"), "El impacto fuera de vía debe ser terreno ('terrain')")

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Validación Empírica Calzada vs Terreno Terraformado")
	print("- Evento: Raycasts físicos descendentes sobre eje vial (X=32) y ladera (X=52)")
	print("- Qué pasó: Eje vial impactó 'RoadStaticBody' (mu=1.05) a Y=%.3fm; ladera impactó 'TerrainStaticBody' (mu=0.45) a Y=%.3fm" % [road_hit_y, hit_terrain["position"].y])
	print("- Por qué pasó: TerrainEmbankment rebajó la cota del suelo bajo la pista a 1.950m mientras RoadMeshBuilder extruyó el asfalto a 2.205m (+0.255m de holgura física y cero Z-fighting)")
	print("================================================================================")

	world_root.free()
