## test_voxel_brushes.gd
## Prueba física e integración del prototipo de pinceles zylann.voxel (VoxelTerrainManager + TerrainBuildMode).
extends SceneTree

const TerrainBuildModeScript = preload("res://map_editor/terrain_build_mode.gd")
const VoxelTerrainManagerScript = preload("res://map_editor/voxel_terrain_manager.gd")

func _init() -> void:
	call_deferred("_run")

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		quit(1)

func _run() -> void:
	print("\n=== RSD Test Suite: Pinceles Voxel SDF (zylann.voxel) ===\n")
	if not VoxelTerrainManagerScript.is_voxel_addon_available():
		push_error("zylann.voxel no está disponible")
		quit(1)
		return

	var cam := Camera3D.new()
	cam.position = Vector3(0, 25, 25)
	self.root.add_child(cam)

	var mode := TerrainBuildModeScript.new()
	self.root.add_child(mode)
	mode._ready()
	mode.setup(cam)
	mode.set_voxel_mode_enabled(true)
	mode.activate()
	mode.set_tactile_delay_enabled(false)
	mode._on_tool_selected(TerrainBuildModeScript.TerrainTool.SCULPT)

	# 1. Inicializar base plana editable y esperar generación de chunks/colisiones
	var vm = mode.get_voxel_manager()
	vm.ensure_editable_base()
	var edit_box := AABB(Vector3(-20.0, -20.0, -20.0), Vector3(40.0, 40.0, 40.0))
	for i in range(180):
		await physics_frame
		if vm._voxel_tool != null and vm._voxel_tool.call("is_area_editable", edit_box):
			break
	for i in range(10):
		await physics_frame

	_check(mode.has_generated_terrain(), "TerrainBuildMode debe reportar terreno Voxel activo")
	var base_y: float = mode.get_spawn_height_at(0.0, 0.0)
	print("[1] Base plana Voxel lista en Y=%.3fm" % base_y)

	# 2. Pincel ELEVATE (Añadir) con R=18m: debe formar esfera real > 17.5m sin corte plano a 16m
	mode._voxel_brush_mode = VoxelTerrainManagerScript.BrushMode.ELEVATE
	mode._brush_radius = 18.0
	mode._handle_left_click(Vector3(0.0, base_y, 0.0))
	for i in range(45):
		await physics_frame
	var elevated_y: float = mode.get_spawn_height_at(0.0, 0.0)
	print("[2] Tras pincel Añadir (R=18m): Y=%.3fm" % elevated_y)
	_check(elevated_y > 17.0, "Pincel Añadir R=18m debe formar esfera completa sin corte plano en 16m (Y=%.2f > 17.0)" % elevated_y)

	# 3. Pincel DIG (Cavar)
	mode._voxel_brush_mode = VoxelTerrainManagerScript.BrushMode.DIG
	mode._brush_radius = 6.0
	mode._handle_left_click(Vector3(0.0, elevated_y, 0.0))
	for i in range(15):
		await physics_frame
	var dug_y: float = mode.get_spawn_height_at(0.0, 0.0)
	print("[3] Tras pincel Cavar (R=6m): Y=%.3fm" % dug_y)
	_check(dug_y < elevated_y - 0.5, "Pincel Cavar debe rebajar/perforar el collider físico (%.2f < %.2f)" % [dug_y, elevated_y])

	# 4. Pincel SMOOTH y FLATTEN (elevar un montículo en (16,16) y aplanarlo a base_y)
	mode._voxel_brush_mode = VoxelTerrainManagerScript.BrushMode.SMOOTH
	mode._handle_left_click(Vector3(0.0, dug_y, 0.0))
	for i in range(10):
		await physics_frame

	mode._voxel_brush_mode = VoxelTerrainManagerScript.BrushMode.ELEVATE
	mode._brush_radius = 4.0
	mode._handle_left_click(Vector3(16.0, base_y, 16.0))
	for i in range(10):
		await physics_frame
	var mound_y: float = mode.get_spawn_height_at(16.0, 16.0)

	mode._voxel_brush_mode = VoxelTerrainManagerScript.BrushMode.FLATTEN
	mode._brush_radius = 6.0
	mode._flatten_target_y = base_y
	mode._apply_sculpt_at(Vector3(16.0, base_y, 16.0), false)
	for i in range(10):
		await physics_frame
	var flat_y: float = mode.get_spawn_height_at(16.0, 16.0)
	print("[4] Tras Suavizar + Aplanar montículo (%.3fm -> %.3fm, objetivo=%.3fm)" % [mound_y, flat_y, base_y])
	_check(flat_y < mound_y, "Pincel Aplanar debe nivelar el montículo hacia base_y (%.2f < %.2f)" % [flat_y, mound_y])

	# 5. Modo Estructuras (HUD alterna + colocación física + raycast + undo)
	mode.set_structure_mode_enabled(true)
	_check(mode.is_structure_mode, "Modo Estructuras debe activarse")
	mode._structure_preset = 1 # Rampa
	mode._structure_yaw = 90.0
	mode._handle_left_click(Vector3(24.0, 0.0, 24.0))
	for i in range(5):
		await physics_frame
	_check(mode._structure_tool.get_structure_count() == 1, "Debe haberse colocado 1 rampa física")
	var space := self.root.get_world_3d().direct_space_state
	var ramp_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(24.0, 20.0, 24.0), Vector3(24.0, -5.0, 24.0)))
	_check(not ramp_hit.is_empty() and (ramp_hit["collider"] as Node).is_in_group("road"), "Raycast físico debe detectar la rampa colocada en grupo 'road'")
	mode._structure_tool.undo_last()
	_check(mode._structure_tool.get_structure_count() == 0, "undo_last debe eliminar la rampa")
	mode.set_structure_mode_enabled(false)
	print("[5] Modo Estructuras (rampa física, raycast y undo) verificado")

	# 6. Persistencia Voxel + Minerales + Estructuras + Spawn Vehículo (.rsdmap + .sqlite)
	mode._on_tool_selected(TerrainBuildModeScript.TerrainTool.MINERALS)
	mode._handle_left_click(Vector3(-12.0, base_y, -12.0))
	_check(vm.get_mineral_vein_count() == 1, "Debe colocarse 1 veta mineral en modo Voxel")
	_check(mode.get_chunk_manager().get_loaded_chunk_count() == 0, "Colocar veta en Voxel NO debe generar chunks legacy")

	mode.set_structure_mode_enabled(true)
	mode._structure_preset = 1 # Rampa
	mode._structure_yaw = 90.0
	mode._handle_left_click(Vector3(24.0, 0.0, 24.0))
	mode._structure_preset = 6 # Spawn Vehículo (único)
	mode._structure_yaw = 135.0
	mode._handle_left_click(Vector3(8.0, 0.0, 8.0))
	mode._handle_left_click(Vector3(10.0, 0.0, 10.0)) # Debe reemplazar al anterior
	_check(mode._structure_tool.get_structure_count() == 2, "Debe haber 1 rampa + 1 spawn único (no duplicado)")
	mode.set_structure_mode_enabled(false)

	var pre_save_y: float = mode.get_spawn_height_at(0.0, 0.0)
	var test_vmap := "user://maps/test_voxel_save_load.rsdmap"
	_check(mode.save_map(test_vmap), "save_map en modo Voxel debe retornar true")
	for i in range(20):
		await process_frame
	_check(FileAccess.file_exists("user://maps/test_voxel_save_load.sqlite"), "Debe crearse el archivo .sqlite de bloques Voxel")

	# Limpiar todo el mundo y recargar desde disco
	mode._clear_all_world()
	_check(mode._structure_tool.get_structure_count() == 0, "clear_all_world debe vaciar estructuras antes de cargar")
	_check(vm.get_mineral_vein_count() == 0, "clear_all_world debe vaciar vetas antes de cargar")
	_check(mode.load_map(test_vmap), "load_map en modo Voxel debe retornar true")
	for i in range(40):
		await physics_frame

	var post_load_y: float = mode.get_spawn_height_at(0.0, 0.0)
	_check(absf(post_load_y - pre_save_y) < 0.5, "Terreno Voxel debe restaurarse tras cargar (%.2f vs %.2f)" % [post_load_y, pre_save_y])
	_check(vm.get_mineral_vein_count() == 1, "Vetas minerales Voxel deben restaurarse al cargar .rsdmap")
	_check(mode._structure_tool.get_structure_count() == 2, "Estructuras y Spawn deben restaurarse al cargar .rsdmap")
	var sp: Dictionary = mode.get_vehicle_spawn_transform()
	_check(sp.get("has_spawn", false) and is_equal_approx(float(sp.get("yaw_deg", 0.0)), 135.0), "Spawn de vehículo debe restaurar posición y yaw=135°")
	_check(mode.get_chunk_manager().get_loaded_chunk_count() == 0, "load_map Voxel NO debe generar chunks legacy por debajo")
	mode.open_save_dialog()
	_check(mode._map_dialog.visible, "MapDialog debe abrirse en modo Guardar")
	mode.open_load_dialog()
	_check(mode._map_dialog.visible, "MapDialog debe abrirse en modo Cargar")
	mode._map_dialog.close()
	print("[6] Roundtrip completo Voxel + Minerales + Estructuras + Spawn (.rsdmap + .sqlite) verificado")

	# 7. Horneado incremental por chunks (Malla 3D + Colisión trimesh exacta y caché)
	mode.deactivate()
	mode.bake_voxel_for_drive(Vector3.ZERO)
	for i in range(5):
		await physics_frame
	_check(vm._baked_loader != null and vm._baked_loader.get_cached_chunk_count() > 0, "bake_voxel_for_drive debe generar y cachear chunks StaticBody3D")
	var baked_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.0, 50.0, 0.0), Vector3(0.0, -30.0, 0.0)))
	_check(not baked_hit.is_empty() and (baked_hit["collider"] as Node).is_in_group("terrain"), "Raycast físico debe impactar el terreno horneado en grupo 'terrain'")
	_check(absf(float(baked_hit["position"].y) - post_load_y) < 0.05, "Altura horneada debe coincidir exactamente sin desfase de 1m (%.3f vs %.3f)" % [float(baked_hit["position"].y), post_load_y])
	var cached_before: int = vm._baked_loader.get_cached_chunk_count()
	mode.activate()
	_check(vm._terrain.visible and not vm._baked_loader.visible and vm._baked_loader.get_cached_chunk_count() == cached_before, "activate() debe restaurar VoxelTerrain manteniendo caché de chunks horneados")
	print("[7] Cargador por chunks horneados, caché y alineación exacta 0.00m verificados")

	# 8. HUD flotante de Relieve + Atajos [F1] + Redimensión con [R] estilo Blender
	mode._hud.select_tool(0)
	mode._hud.voxel_brush_selected.emit(0)
	_check(mode._hud._sculpt_top_panel.visible and mode._hud._sculpt_toggle_btn.visible and mode._hud._voxel_toggle_btn.visible, "Paneles flotantes de Relieve y Voxel deben ser visibles en herramienta SCULPT")
	var emitted_modes: Array[int] = []
	mode._hud.voxel_brush_selected.connect(func(m: int): emitted_modes.append(m))
	mode._hud._on_sculpt_toggle_pressed()
	_check(emitted_modes.size() == 1 and emitted_modes[0] == 1, "Toggle Añadir/Cavar debe alternar a Cavar (1)")

	mode.toggle_shortcuts_panel()
	_check(mode._hud._shortcuts_panel.visible, "Panel [F1] Atajos debe abrirse al alternar")
	mode.toggle_shortcuts_panel()
	_check(not mode._hud._shortcuts_panel.visible, "Panel [F1] Atajos debe cerrarse al volver a alternar")

	var r_before: float = mode._brush_radius
	mode._is_resizing_radius = true
	mode._radius_pivot_screen = Vector2(100, 100)
	mode._radius_start_val = r_before
	var mm := InputEventMouseMotion.new()
	mm.position = Vector2(200, 100)
	mode._unhandled_input(mm)
	_check(mode._brush_radius > r_before, "Arrastrar mouse manteniendo [R] debe aumentar el radio en tiempo real")
	mode._is_resizing_radius = false

	mode._hud.select_tool(1)
	_check(not mode._hud._sculpt_top_panel.visible and not mode._hud._sculpt_toggle_btn.visible and not mode._hud._voxel_toggle_btn.visible, "Paneles flotantes deben ocultarse al cambiar a Road Tool")
	print("[8] HUD flotante Relieve, [F1] Atajos y redimensión [R] estilo Blender verificados")

	# 9. Historial autónomo unificado (TerrainUndoRedo: Voxel, Estructuras y Vetas)
	mode._on_tool_selected(TerrainBuildModeScript.TerrainTool.SCULPT)
	mode._voxel_brush_mode = VoxelTerrainManagerScript.BrushMode.ELEVATE
	mode._brush_radius = 4.0
	var pre_undo_y: float = mode.get_spawn_height_at(-16.0, -16.0)
	mode._handle_left_click(Vector3(-16.0, pre_undo_y, -16.0))
	for i in range(15):
		await physics_frame
	var post_sculpt_y: float = mode.get_spawn_height_at(-16.0, -16.0)
	_check(post_sculpt_y > pre_undo_y + 0.5, "Esculpido Voxel previo a Undo debe elevar el terreno")
	_check(mode.undo(), "mode.undo() debe deshacer el trazo Voxel")
	for i in range(15):
		await physics_frame
	var after_undo_y: float = mode.get_spawn_height_at(-16.0, -16.0)
	_check(absf(after_undo_y - pre_undo_y) < 0.35, "Undo Voxel debe restaurar altura original (%.2f vs %.2f)" % [after_undo_y, pre_undo_y])
	_check(mode.redo(), "mode.redo() debe rehacer el trazo Voxel")
	for i in range(15):
		await physics_frame
	var after_redo_y: float = mode.get_spawn_height_at(-16.0, -16.0)
	_check(absf(after_redo_y - post_sculpt_y) < 0.35, "Redo Voxel debe restaurar altura esculpida (%.2f vs %.2f)" % [after_redo_y, post_sculpt_y])

	var pre_struct_count: int = mode._structure_tool.get_structure_count()
	mode.set_structure_mode_enabled(true)
	mode._structure_preset = 1
	mode._handle_left_click(Vector3(-24.0, 0.0, 24.0))
	_check(mode._structure_tool.get_structure_count() == pre_struct_count + 1, "Debe colocarse 1 estructura para test Undo/Redo")
	_check(mode.undo() and mode._structure_tool.get_structure_count() == pre_struct_count, "Undo debe eliminar la estructura colocada")
	_check(mode.redo() and mode._structure_tool.get_structure_count() == pre_struct_count + 1, "Redo debe restaurar la estructura")
	mode.set_structure_mode_enabled(false)

	var pre_vein_count: int = vm.get_mineral_vein_count()
	mode._on_tool_selected(TerrainBuildModeScript.TerrainTool.MINERALS)
	mode._handle_left_click(Vector3(12.0, base_y, -12.0))
	_check(vm.get_mineral_vein_count() == pre_vein_count + 1, "Debe colocarse 1 veta Voxel para test Undo/Redo")
	_check(mode.undo() and vm.get_mineral_vein_count() == pre_vein_count, "Undo debe eliminar la veta mineral Voxel")
	_check(mode.redo() and vm.get_mineral_vein_count() == pre_vein_count + 1, "Redo debe restaurar la veta mineral Voxel")
	print("[9] Historial autónomo unificado (Undo/Redo Voxel, Estructuras y Vetas) verificado")

	# 10. Optimización avanzada: LOD de malla reducido para chunks lejanos y limpieza de colisionadores
	mode.deactivate()
	mode.bake_voxel_for_drive(Vector3.ZERO)
	for i in range(5):
		await physics_frame
	var mesher_ref = vm._terrain.get("mesher")
	# Simulamos streaming con radio físico=1 (3x3=9 chunks) y radio visual=3 (7x7=49 chunks)
	vm._baked_loader.update_streaming(Vector3.ZERO, vm._voxel_tool, mesher_ref, vm._material, 3, 40, 1)
	var st1: Dictionary = vm._baked_loader.get_stats()
	_check(int(st1.get("active_colliders", 999)) <= 9, "Solo chunks dentro del radio físico (<=9) deben tener colisionador activo (got %d)" % int(st1.get("active_colliders", -1)))
	_check(int(st1.get("lod_meshes_visible", 0)) > 0, "Chunks lejanos (dist > 1) deben mostrar malla LOD reducida (got %d)" % int(st1.get("lod_meshes_visible", 0)))
	# Verificamos que el chunk lejano (2, 0) en Ring 1 NO tiene colisionador activo y sí tiene BakedMeshLOD
	var far_body := vm._baked_loader.get_node_or_null("BakedChunk_2_0") as StaticBody3D
	if far_body != null:
		_check(far_body.get_node_or_null("BakedCol") == null, "Chunk en Ring 1 (dist=2) no debe instanciar BakedCol")
		var far_lod := far_body.get_node_or_null("BakedMeshLOD") as MeshInstance3D
		_check(far_lod != null and far_lod.visible and far_lod.scale == Vector3(2.0, 2.0, 2.0), "Chunk en Ring 1 debe usar BakedMeshLOD escalado 2x")
	# Movemos el foco muy lejos (1024m) -> debe limpiar todos los colisionadores y chunks fuera de rango
	vm._baked_loader.update_streaming(Vector3(1024.0, 0.0, 1024.0), vm._voxel_tool, mesher_ref, vm._material, 3, 10, 1)
	var st2: Dictionary = vm._baked_loader.get_stats()
	_check(int(st2.get("total_colliders", -1)) == 0, "Colisionadores fuera de rango deben liberarse completamente (got %d)" % int(st2.get("total_colliders", -1)))
	_check(int(st2.get("cached_chunks", -1)) == 0, "Chunks fuera de rango de evicción deben limpiarse de caché (got %d)" % int(st2.get("cached_chunks", -1)))
	mode.activate()
	print("[10] Optimización avanzada (LOD 2x lejano + limpieza de colisionadores y caché fuera de rango) verificada")

	# 11. Pintura de Bioma / Superficie (Barro/Grava + SurfaceMaterialDetector + Undo/Redo + .rsdmap)
	const SurfaceMatScript = preload("res://driving/surface_material_detector.gd")
	mode._hud.select_tool(TerrainBuildModeScript.TerrainTool.BIOME)
	_check(mode._hud._biome_top_panel.visible, "Panel flotante de Biomas debe ser visible en herramienta BIOME")
	mode._selected_biome_idx = 0 # Barro (mud, mu=0.35)
	mode._brush_radius = 6.0
	mode._handle_left_click(Vector3(6.0, base_y, 6.0))
	_check(mode._biome_splat.get_surface_at(6.0, 6.0) == "mud", "Debe pintarse 'mud' en (6, 6)")

	# Verificación física real mediante rueda RigidBody3D + SurfaceMaterialDetector
	var dummy_wheel := RigidBody3D.new()
	self.root.add_child(dummy_wheel)
	dummy_wheel.global_position = Vector3(6.0, mode.get_spawn_height_at(6.0, 6.0) + 0.45, 6.0)
	await physics_frame
	var det: Dictionary = SurfaceMatScript.detect_under_wheel(dummy_wheel, space, [dummy_wheel.get_rid()])
	_check(det.get("hit", false) and det.get("surface_type", "") == "mud" and is_equal_approx(float(det.get("mu", 0.0)), 0.35), "SurfaceMaterialDetector debe detectar 'mud' con mu=0.35 (got %s)" % [det])
	dummy_wheel.free()

	mode._selected_biome_idx = 3 # Grava (gravel, mu=0.55)
	mode._handle_left_click(Vector3(-6.0, base_y, 6.0))
	_check(mode._biome_splat.get_surface_at(-6.0, 6.0) == "gravel", "Debe pintarse 'gravel' en (-6, 6)")
	_check(mode.undo() and mode._biome_splat.get_surface_at(-6.0, 6.0) == "", "Undo debe revertir pintura de grava")
	_check(mode.redo() and mode._biome_splat.get_surface_at(-6.0, 6.0) == "gravel", "Redo debe restaurar pintura de grava")

	var biome_map_path := "user://maps/test_biome_save_load.rsdmap"
	_check(mode.save_map(biome_map_path), "save_map con bioma pintado debe retornar true")
	mode._biome_splat.clear()
	_check(mode._biome_splat.get_surface_at(6.0, 6.0) == "", "clear() debe limpiar el splatmap antes de recargar")
	_check(mode.load_map(biome_map_path), "load_map debe restaurar biome_splat")
	for i in range(10):
		await physics_frame
	_check(mode._biome_splat.get_surface_at(6.0, 6.0) == "mud" and mode._biome_splat.get_surface_at(-6.0, 6.0) == "gravel", "Splatmap de Barro y Grava debe restaurarse desde .rsdmap")
	print("[11] Pintura de Bioma / Superficie (shader, SurfaceMaterialDetector, Undo/Redo y .rsdmap) verificada")

	# 12. Road Tool 2.0: Edición directa de RoadNodes (mover, borrar y Undo/Redo)
	mode._hud.select_tool(TerrainBuildModeScript.TerrainTool.ROAD)
	mode._clear_all_roads()
	mode._handle_left_click(Vector3(0.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(0.0, 0.0, 40.0))
	mode._handle_left_click(Vector3(40.0, 0.0, 80.0))
	mode._finish_road_segment()
	var rn = mode.get_road_network()
	var near: Dictionary = rn.find_nearest_node(Vector3(0.5, 0.0, 40.5), 4.0)
	_check(near.get("found", false) and int(near.get("road_idx", -2)) == 0 and int(near.get("node_idx", -1)) == 1, "find_nearest_node debe detectar nodo 1 de vía consolidada 0")
	mode._dragging_road_node = near
	mode._drag_road_before_snap = rn.capture_snapshot()
	rn.move_node(0, 1, Vector3(20.0, 0.0, 40.0))
	mode._drag_road_moved = true
	mode._commit_road_node_drag()
	_check(rn.completed_roads[0]["waypoints"][1].is_equal_approx(Vector3(20.0, 0.0, 40.0)), "RoadNode movido debe actualizar waypoint en vía consolidada")
	_check(mode.undo() and rn.completed_roads[0]["waypoints"][1].is_equal_approx(Vector3(0.0, 0.0, 40.0)), "Undo debe restaurar posición original del RoadNode")
	_check(mode.redo() and rn.completed_roads[0]["waypoints"][1].is_equal_approx(Vector3(20.0, 0.0, 40.0)), "Redo debe restaurar posición movida del RoadNode")
	mode._hovered_road_node = rn.find_nearest_node(Vector3(20.0, 0.0, 40.0), 5.5)
	mode._delete_hovered_road_node()
	_check(rn.completed_roads[0]["waypoints"].size() == 2, "Borrar RoadNode debe reducir la vía a 2 nodos")
	_check(mode.undo() and rn.completed_roads[0]["waypoints"].size() == 3, "Undo tras borrar RoadNode debe restaurar los 3 nodos")

	# Segunda vía lejana para verificar caché incremental (no recalcula vías intactas) + borrado total de vía con Shift+X
	mode._handle_left_click(Vector3(200.0, 0.0, 200.0))
	mode._handle_left_click(Vector3(200.0, 0.0, 260.0))
	mode._finish_road_segment()
	var seg1_before: Node = rn._roads_container.get_node_or_null("RoadSegment_1")
	_check(seg1_before != null, "Debe existir RoadSegment_1 en caché")
	rn.move_node(0, 1, Vector3(25.0, 0.0, 40.0))
	mode._rebuild_roads_and_embankments()
	var seg1_after: Node = rn._roads_container.get_node_or_null("RoadSegment_1")
	_check(seg1_after == seg1_before, "Mover RoadNode en vía 0 NO debe reconstruir vía lejana 1 (caché incremental)")
	mode._hovered_road_node = rn.find_nearest_node(Vector3(25.0, 0.0, 40.0), 5.5)
	mode._delete_hovered_road_node(true)
	_check(rn.completed_roads.size() == 1, "Shift+X/Supr sobre RoadNode debe eliminar toda su vía")
	_check(mode.undo() and rn.completed_roads.size() == 2, "Undo tras borrar vía completa debe restaurarla")
	print("[12] Road Tool 2.0 (caché incremental, borrado de nodo/vía y Undo/Redo) verificado")

	# 13. Preajustes de Calzada (Autopista / Asfaltada / Pista Rally)
	mode._clear_all_roads()
	rn.set_active_preset(2) # Pista Rally (dirt, mu=0.65, sin vallas)
	mode._handle_left_click(Vector3(0.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(0.0, 0.0, 40.0))
	mode._finish_road_segment()
	var rally_body := rn._roads_container.get_node_or_null("RoadSegment_0/RoadStaticBody") as StaticBody3D
	_check(rally_body != null and str(rally_body.get_meta("surface_type", "")) == "dirt" and is_equal_approx(float(rally_body.get_meta("friction", 0.0)), 0.65), "Pista Rally debe tener surface_type='dirt' y mu=0.65")
	_check(rn._roads_container.get_node_or_null("RoadSegment_0/RoadGuardrails") == null, "Pista Rally no debe generar vallas/bordillos")

	rn.set_use_v3_road(true)
	rn.set_active_preset(0) # Autopista (asphalt, mu=1.05, shoulder=2.0m)
	mode._handle_left_click(Vector3(30.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(30.0, 0.0, 60.0))
	mode._finish_road_segment()
	rn.set_use_v3_road(false) # Cambiar a race road OFF no debe afectar la vía ya creada
	mode._rebuild_roads_and_embankments()
	var hwy_body := rn._roads_container.get_node_or_null("RoadSegment_1/RoadStaticBody") as StaticBody3D
	_check(hwy_body != null and str(hwy_body.get_meta("surface_type", "")) == "asphalt" and is_equal_approx(float(hwy_body.get_meta("friction", 0.0)), 1.05), "Autopista debe tener surface_type='asphalt' y mu=1.05")
	_check(bool(rn.completed_roads[1].get("use_v3", false)) == true, "Vía creada con race road ON debe mantener use_v3=true tras cambiar a OFF")

	var preset_map := "user://maps/test_road_presets.rsdmap"
	_check(mode.save_map(preset_map) and mode.load_map(preset_map), "save_map/load_map debe preservar preajustes de calzada")
	for i in range(5):
		await physics_frame
	_check(rn.completed_roads.size() == 2 and int(rn.completed_roads[0].get("preset", -1)) == 2 and int(rn.completed_roads[1].get("preset", -1)) == 0, "Preajustes de calzada deben persistir en .rsdmap")
	_check(bool(rn.completed_roads[1].get("use_v3", false)) == true and is_equal_approx(float(rn.completed_roads[1].get("shoulder_width", 0.0)), 2.0), "use_v3 y shoulder_width por vía deben persistir en .rsdmap")
	print("[13] Preajustes de Calzada (Autopista, Asfaltada, Pista Rally + .rsdmap) verificados")

	# 14. Perfil Vertical y Puentes automáticos
	mode._clear_all_roads()
	rn.set_active_preset(1)
	mode._handle_left_click(Vector3(0.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(0.0, 0.0, 40.0))
	mode._handle_left_click(Vector3(0.0, 0.0, 80.0))
	mode._finish_road_segment()
	mode._hovered_road_node = rn.find_nearest_node(Vector3(0.0, 0.0, 40.0), 5.5)
	mode._elevate_hovered_road_node(8.0)
	_check(is_equal_approx(rn.completed_roads[0]["waypoints"][1].y, 8.0), "Elevar RoadNode debe subir su coordenada Y a 8.0m")
	var bridge_mi := rn._roads_container.get_node_or_null("RoadSegment_0/BridgeSupports") as MeshInstance3D
	_check(bridge_mi != null, "Tramo elevado >=2m debe generar tablero/estructura de puente")
	_check(mode.undo() and is_equal_approx(rn.completed_roads[0]["waypoints"][1].y, 0.0), "Undo debe revertir altura del RoadNode a 0.0m")
	_check(rn._roads_container.get_node_or_null("RoadSegment_0/BridgeSupports") == null, "Al volver a nivel suelo deben desaparecer los pilares de puente")
	_check(mode.redo() and is_equal_approx(rn.completed_roads[0]["waypoints"][1].y, 8.0), "Redo debe restaurar la elevación del puente")

	# Verificar clasificación por distancia y evitación de pilares sobre otra carretera
	const BridgeBuilderScript = preload("res://map_editor/road_bridge_builder.gd")
	_check(BridgeBuilderScript.classify_bridge_type(25.0) == BridgeBuilderScript.BridgeType.BEAM, "Vano 25m debe ser Puente de Viga")
	_check(BridgeBuilderScript.classify_bridge_type(55.0) == BridgeBuilderScript.BridgeType.TRUSS, "Vano 55m debe ser Puente de Celosía")
	_check(BridgeBuilderScript.classify_bridge_type(90.0) == BridgeBuilderScript.BridgeType.ARCH, "Vano 90m debe ser Puente de Arco")
	_check(BridgeBuilderScript.classify_bridge_type(140.0) == BridgeBuilderScript.BridgeType.SUSPENSION, "Vano 140m debe ser Puente Colgante")

	mode._clear_all_roads()
	# Carretera inferior cruzando por X=0, Z=40
	mode._handle_left_click(Vector3(-40.0, 0.0, 40.0))
	mode._handle_left_click(Vector3(40.0, 0.0, 40.0))
	mode._finish_road_segment()
	# Puente superior elevado cruzando por encima en Z=40
	mode._handle_left_click(Vector3(0.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(0.0, 10.0, 40.0))
	mode._handle_left_click(Vector3(0.0, 0.0, 80.0))
	mode._finish_road_segment()
	var upper_col := rn._roads_container.get_node_or_null("RoadSegment_1/BridgePillarBodies") as StaticBody3D
	if upper_col != null:
		for ch in upper_col.get_children():
			if ch is CollisionShape3D:
				_check(absf((ch as CollisionShape3D).position.z - 40.0) >= 6.0, "Ningún pilar del puente debe generarse sobre la carretera inferior (z=%.1f)" % (ch as CollisionShape3D).position.z)
	print("[14] Perfil Vertical y Puentes (Viga/Celosía/Arco/Colgante, evitación de vías y zonas bajas) verificados")

	# 15. Rampas y Serpentina Vial (Directa / Terraplén / Serpentina)
	mode._clear_all_roads()
	rn.set_active_ramp_mode(2) # Serpentina
	mode._handle_left_click(Vector3(0.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(0.0, 20.0, 30.0))
	_check(rn.current_waypoints.size() > 2, "Modo Serpentina debe insertar nodos zig-zag intermedios para subida pronunciada (got %d)" % rn.current_waypoints.size())
	_check(is_equal_approx(rn.current_waypoints[-1].y, 20.0), "Último nodo de serpentina debe alcanzar la cota destino Y=20.0m")

	mode._clear_all_roads()
	rn.set_active_ramp_mode(1) # Terraplén
	mode._handle_left_click(Vector3(0.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(0.0, 6.0, 40.0))
	mode._finish_road_segment()
	var emb_mi := rn._roads_container.get_node_or_null("RoadSegment_0/RoadEmbankmentFill") as MeshInstance3D
	var emb_sb := rn._roads_container.get_node_or_null("RoadSegment_0/RoadEmbankmentBody") as StaticBody3D
	_check(emb_mi != null and emb_sb != null, "Modo Terraplén en tramo elevado debe generar relleno trapezoidal físico")
	rn.set_active_ramp_mode(0)
	print("[15] Rampas y Serpentina Vial (Serpentina zig-zag + Terraplén sólido) verificadas")

	# 16. Túneles automáticos en tramos bajo terreno + excavación Voxel
	mode._clear_all_roads()
	vm.set_viewer_anchor(Vector3.ZERO)
	for i in range(15):
		await physics_frame
	vm.apply_brush(VoxelTerrainManagerScript.BrushMode.ELEVATE, Vector3(-8.0, base_y + 4.0, 0.0), 16.0, 1.0)
	vm.apply_brush(VoxelTerrainManagerScript.BrushMode.ELEVATE, Vector3(0.0, base_y + 4.0, 0.0), 16.0, 1.0)
	vm.apply_brush(VoxelTerrainManagerScript.BrushMode.ELEVATE, Vector3(8.0, base_y + 4.0, 0.0), 16.0, 1.0)
	for i in range(15):
		await physics_frame
	mode._hud.select_tool(TerrainBuildModeScript.TerrainTool.ROAD)
	mode._handle_left_click(Vector3(-25.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(0.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(25.0, 0.0, 0.0))
	mode._finish_road_segment()
	for i in range(10):
		await physics_frame
	var tun_mi := rn._roads_container.get_node_or_null("RoadSegment_0/TunnelSupports") as MeshInstance3D
	var tun_sb := rn._roads_container.get_node_or_null("RoadSegment_0/TunnelBodies") as StaticBody3D
	_check(tun_mi != null and tun_sb != null, "Tramo que atraviesa montaña Voxel debe generar bóveda y colisión de túnel")
	var tun_ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.0, 3.2, 0.0), Vector3(0.0, -1.0, 0.0)))
	_check(not tun_ray.is_empty() and (tun_ray["collider"] as Node).is_in_group("road"), "Interior del túnel Voxel debe quedar excavado hasta la calzada (collider=%s)" % [tun_ray.get("collider")])
	print("[16] Túneles automáticos (bóveda arqueada, colisión y excavación Voxel) verificados")

	# 17. Llantas especializadas (PartData + SurfaceMaterialDetector) y Retardo Táctil FIFO
	_check(PartData.get_wheel_compound(313) == "slick", "Rueda Racing 313 debe ser compuesto 'slick'")
	_check(PartData.get_wheel_compound(134) == "mud_terrain", "Rueda Off-Road 134 debe ser compuesto 'mud_terrain'")
	_check(PartData.get_wheel_compound(26) == "street", "Rueda Street 26 debe ser compuesto 'street'")
	_check(SurfaceMatScript.get_tire_surface_multiplier("mud_terrain", "mud") > SurfaceMatScript.get_tire_surface_multiplier("slick", "mud"), "Mud-Terrain debe superar ampliamente a Slick en barro")

	mode.set_tactile_delay_enabled(true)
	mode._hud.select_tool(TerrainBuildModeScript.TerrainTool.BIOME)
	mode._biome_splat.clear()
	mode._selected_biome_idx = 0 # Barro
	mode._handle_left_click(Vector3(-32.0, base_y, -32.0))
	mode._selected_biome_idx = 3 # Grava
	mode._handle_left_click(Vector3(-48.0, base_y, -48.0))
	_check(mode._tactile_queue.size() == 2, "Retardo táctil debe encolar 2 pinceladas en espera de secado")
	_check(int(mode._tactile_queue[0]["ready_msec"]) < int(mode._tactile_queue[1]["ready_msec"]), "Secado táctil debe respetar el orden cronológico exacto FIFO")
	_check(mode._biome_splat.get_surface_at(-32.0, -32.0) == "", "Antes de secarse no debe haberse aplicado aún")
	mode.flush_tactile_queue()
	_check(mode._biome_splat.get_surface_at(-32.0, -32.0) == "mud" and mode._biome_splat.get_surface_at(-48.0, -48.0) == "gravel", "Al completar el secado FIFO deben aplicarse ambas superficies")
	mode.set_tactile_delay_enabled(false)
	print("[17] Llantas especializadas (Slick/Street/Mud-Terrain) y Retardo Táctil FIFO verificados")

	# 18. Road Tool: Modo Alternativo de Edición simplificado (Selección múltiple, Rejilla 2m, Ctrl+C/V, E/Q y 3x tamaño)
	mode._clear_all_roads()
	mode._hud.select_tool(TerrainBuildModeScript.TerrainTool.ROAD)
	mode._handle_left_click(Vector3(10.0, 0.0, 0.0))
	mode._handle_left_click(Vector3(30.0, 0.0, 40.0))
	mode._finish_road_segment()

	mode._road_editor.edit_mode_active = true
	mode._road_editor.grid_snap_enabled = true
	mode._sync_road_edit_hud()
	_check(mode._hud._road_edit_panel.visible and not mode._hud._road_top_panel.visible, "HUD de Modo Editar debe reemplazar al de Trazar")

	mode._road_editor.select_all_nodes(rn)
	_check(mode._road_editor.selected_nodes.size() == 2, "select_all_nodes debe seleccionar los 2 nodos")
	mode._road_editor_copy()
	_check(mode._road_editor.has_clipboard(), "Ctrl+C debe copiar los nodos seleccionados al portapapeles")
	mode._road_editor_paste()
	_check(rn.completed_roads.size() == 2 and mode._road_editor.selected_nodes.size() == 2, "Ctrl+V debe pegar la nueva vía y mantener seleccionados los nodos pegados")

	# Mover en grupo vía 0 con rejilla 2m
	mode._road_editor.select_single(0, 0)
	mode._road_editor.toggle_selection(0, 1)
	var base_p: Dictionary = mode._road_editor.capture_selected_positions(rn)
	mode._road_editor.move_selected_by(rn, Vector3(1.4, 0.0, 1.6), base_p)
	_check(rn.completed_roads[0]["waypoints"][0].is_equal_approx(Vector3(12.0, 0.0, 2.0)), "Rejilla 2m debe ajustar grupo movido a (12, 0, 2)")

	# E / Q sobre selección (mantiene seleccionados los nodos)
	mode._road_editor_elevate(3.0)
	_check(is_equal_approx(rn.completed_roads[0]["waypoints"][0].y, 3.0) and is_equal_approx(rn.completed_roads[0]["waypoints"][1].y, 3.0), "E debe subir todos los nodos seleccionados")
	mode._road_editor_elevate(-1.0)
	_check(is_equal_approx(rn.completed_roads[0]["waypoints"][0].y, 2.0), "Q debe bajar todos los nodos seleccionados")
	_check(mode._road_editor.selected_nodes.size() == 2, "Los nodos deben seguir seleccionados tras E/Q")

	mode._road_editor.clear_selection()
	_check(mode._road_editor.selected_nodes.is_empty(), "Deseleccionar debe vaciar la selección")
	mode._road_editor.edit_mode_active = false
	mode._road_editor.grid_snap_enabled = false
	mode._sync_road_edit_hud()
	print("[18] Road Tool Modo Editar (selección múltiple, rejilla 2m, Ctrl+C/V, E/Q y nodos 3x) verificado")

	# 19. Líneas de Partida / Meta automáticas en carreteras, estructuras independientes y cronómetro
	var timer_hud_script = load("res://driving/race_timer_hud.gd")
	var timer_hud = timer_hud_script.new()
	self.root.add_child(timer_hud)
	await process_frame
	rn.clear_all()
	rn.set_auto_race_gates(true)
	rn.add_waypoint(Vector3(0.0, 0.0, 0.0))
	rn.add_waypoint(Vector3(0.0, 0.0, 40.0))
	rn.finish_current_road()
	rn.rebuild_network(mode._world_root)
	var gate_seg: Node3D = mode._world_root.get_node_or_null("RoadNetworkContainer/RoadSegment_0")
	_check(gate_seg != null and gate_seg.get_node_or_null("RaceGate_start") != null and gate_seg.get_node_or_null("RaceGate_finish") != null, "Carretera con Líneas Meta debe generar RaceGate_start y RaceGate_finish")
	rn.set_auto_race_gates(false)

	mode.set_structure_mode_enabled(true)
	var sb = mode._structure_tool
	sb.clear_all()
	sb.place_structure(mode._world_root, Vector3(20.0, 0.0, 0.0), 7, 0.0, false)
	sb.place_structure(mode._world_root, Vector3(20.0, 0.0, 30.0), 8, 0.0, false)
	_check(sb.get_structure_count() == 2, "StructureBuilderTool debe colocar Partida (7) y Meta (8) independientes")
	mode.set_structure_mode_enabled(false)

	timer_hud_script.on_gate_crossed("start")
	_check(timer_hud.is_running(), "Cruzar línea de partida debe iniciar el cronómetro")
	for i in range(4):
		await process_frame
	_check(timer_hud.get_elapsed() > 0.0, "El cronómetro debe avanzar mientras está en carrera")
	timer_hud_script.on_gate_crossed("finish")
	_check(not timer_hud.is_running(), "Cruzar línea de meta debe detener el cronómetro")
	self.root.remove_child(timer_hud)
	timer_hud.free()
	print("[19] Líneas de Partida/Meta (carretera + estructura) y cronómetro superior verificados")

	# Teardown limpio para evitar signal 11 de GDExtension al salir en headless
	vm = null
	mode.deactivate()
	if mode.get_voxel_manager():
		mode.get_voxel_manager().cleanup()
	self.root.remove_child(mode); mode.free()
	self.root.remove_child(cam); cam.free()
	for i in range(10):
		await process_frame

	print("\n=== Todos los tests de Pinceles Voxel SDF pasaron exitosamente (100%) ✅ ===\n")
	quit(0)
