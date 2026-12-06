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
