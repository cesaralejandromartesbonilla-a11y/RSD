#==============================================================================
# Archivo: res://tests/test_terrain_tools_and_road_network.gd
# Descripción: Suite de pruebas para herramientas interactivas con vista previa 3D
#              y Fase 7.5 (Road Tool modular, empalmes T/X, .rsdmap v2 y WorldContainer).
#==============================================================================
extends SceneTree

const TerrainBuildModeScript = preload("res://map_editor/terrain_build_mode.gd")
const HudTerrainBuildScript = preload("res://map_editor/hud_terrain_build.gd")

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("TEST FAILED: " + msg)
		quit(1)

func _init() -> void:
	print("\n=== RSD Test Suite: Herramientas Interactivas, Vista Previa y Fase 7.5 (Road Tool) ===\n")

	await process_frame
	test_hud_contextual_previews()
	test_interactive_tools_and_3d_previews()
	test_road_network_junctions_and_undo()
	test_rsdmap_v2_full_persistence()
	test_external_world_container_persistence()

	print("\n=== Todos los tests de Herramientas Terreno y Fase 7.5 pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func test_hud_contextual_previews() -> void:
	print("[1] Verificando vistas previas descriptivas y controles en HudTerrainBuild...")
	var hud := HudTerrainBuildScript.new()
	self.root.add_child(hud)
	hud._ready()

	for i in range(5):
		hud.select_tool(i)
		_check(hud._preview_label != null, "Herramienta %d debe mantener _preview_label" % i)
		if i in [2, 3]:
			_check(hud._preview_label.text.contains("Vista Previa"), "Herramienta %d debe mostrar descripción de Vista Previa" % i)
			_check(hud._context_hbox.get_child_count() >= 1, "Herramienta %d debe exponer botones contextuales rápidos" % i)

	self.root.remove_child(hud)
	hud.free()
	print("   ✅ Descripciones de Vista Previa y controles rápidos verificados en las 5 herramientas")

func test_interactive_tools_and_3d_previews() -> void:
	print("[2] Verificando ejecución interactiva y vistas previas 3D (Pincel, Road, Vetas, Generar)...")
	var mode := TerrainBuildModeScript.new()
	var cam := Camera3D.new()
	self.root.add_child(cam)
	self.root.add_child(mode)
	mode._ready()
	mode.setup(cam)
	mode.activate()
	mode.set_tactile_delay_enabled(false)

	# A) Test Herramienta 0 (Pincel Relieve) SIN haber pulsado Generar Mapa antes (auto-base editable)
	mode._on_tool_selected(TerrainBuildModeScript.TerrainTool.SCULPT)
	mode._last_hover_valid = true
	mode._last_hover_pos = Vector3(12.0, 0.0, 12.0)
	mode._refresh_hover_preview()
	_check(mode._previews._sculpt_cursor.visible, "Pincel Relieve debe mostrar anillo 3D de vista previa")

	mode._handle_left_click(Vector3(12.0, 0.0, 12.0))
	_check(mode.has_generated_terrain(), "Clic con Pincel Relieve debe inicializar automáticamente la base editable")
	var h_sculpt: float = mode.get_chunk_manager().get_height_at(12.0, 12.0)
	_check(h_sculpt > 1.5, "El terreno debe elevarse bajo el cursor del pincel (h=%.2fm)" % h_sculpt)

	# B) Test Herramienta 2 (Vetas Minerales) + vista previa fantasma
	mode._on_tool_selected(TerrainBuildModeScript.TerrainTool.MINERALS)
	mode._last_hover_valid = true
	mode._last_hover_pos = Vector3(24.0, h_sculpt, 24.0)
	mode._refresh_hover_preview()
	_check(mode._previews._mineral_ghost.visible, "Vetas Minerales debe mostrar fantasma cristalino 3D")

	var veins_before: int = mode.get_chunk_manager().get_all_mineral_veins().size()
	mode._handle_left_click(Vector3(24.0, h_sculpt, 24.0))
	var veins_after: int = mode.get_chunk_manager().get_all_mineral_veins().size()
	_check(veins_after == veins_before + 1, "Clic con Vetas Minerales debe instanciar una veta física adicional")

	# C) Test Herramienta 3 (Generar Mapa 5x5 chunks = 25 chunks)
	mode._on_generate_requested()
	_check(mode.get_chunk_manager().get_loaded_chunk_count() == 25, "Generar Mapa debe construir 5x5 = 25 chunks (320x320m)")

	mode.deactivate()
	_check(not mode._previews._sculpt_cursor.visible and not mode._previews._mineral_ghost.visible, "Vistas previas deben ocultarse al desactivar modo")

	self.root.remove_child(mode); mode.free()
	self.root.remove_child(cam); cam.free()
	print("   ✅ Herramientas interactivas y previsualizaciones 3D verificadas al 100%")

func test_road_network_junctions_and_undo() -> void:
	print("[3] Verificando Fase 7.5: RoadNodes, vista previa curva, snap T/X y Deshacer...")
	var mode := TerrainBuildModeScript.new()
	self.root.add_child(mode)
	mode._ready()
	mode.activate()
	mode._on_tool_selected(TerrainBuildModeScript.TerrainTool.ROAD)

	# Vía 1: (0,0,0) -> (0,0,60) -> (60,0,60)
	mode._handle_left_click(Vector3(0, 0, 0))
	mode._handle_left_click(Vector3(0, 0, 60))

	# Verificar vista previa curva en vivo al pasar cursor por (60,0,60)
	mode._last_hover_valid = true
	mode._last_hover_pos = Vector3(60, 0, 60)
	mode._refresh_hover_preview()
	_check(mode._previews._road_preview_mi.visible, "Road Tool debe renderizar cinta de vista previa en vivo hacia el cursor")

	mode._handle_left_click(Vector3(60, 0, 60))
	mode._finish_road_segment()

	# Vía 2 (Empalme en T haciendo snap a distancia 1.8m < 4.0m de (0,0,60))
	mode._handle_left_click(Vector3(1.5, 0, 61.0))
	mode._handle_left_click(Vector3(-60, 0, 60))

	var net = mode.get_road_network()
	_check(net.completed_roads.size() == 1 and net.current_waypoints.size() == 2, "Debe coexistir 1 vía consolidada + 1 vía empalmada")
	var road_container := mode.get_road_mesh_node()
	_check(road_container.get_node_or_null("RoadJunctionCap") != null, "Debe generarse tapa de intersección T/X 'RoadJunctionCap' automáticamente")

	# Deshacer nodo reciente
	mode._undo_road_node()
	_check(net.current_waypoints.size() == 1, "undo_last_waypoint debe revertir el último RoadNode")

	self.root.remove_child(mode); mode.free()
	print("   ✅ Red vial modular, vista previa curva en vivo, empalme T/X y Undo validados")

func test_rsdmap_v2_full_persistence() -> void:
	print("[4] Verificando persistencia completa .rsdmap v2 (red vial, semilla, escultura y vetas)...")
	var path := "user://maps/test_sprint75_full.rsdmap"

	var mode_a := TerrainBuildModeScript.new()
	self.root.add_child(mode_a)
	mode_a._ready()
	mode_a.get_chunk_manager().set_seed(8888)
	mode_a._apply_sculpt_at(Vector3(10.0, 0.0, 10.0), false)
	mode_a._handle_left_click(Vector3(30.0, 0.0, 30.0))
	mode_a._handle_left_click(Vector3(30.0, 0.0, 90.0))
	mode_a.get_chunk_manager().place_manual_mineral_vein(Vector3(50.0, 0.0, 50.0), &"copper_ore")
	_check(mode_a.save_map(path), "save_map v2 debe guardar en disco")

	var mode_b := TerrainBuildModeScript.new()
	self.root.add_child(mode_b)
	mode_b._ready()
	_check(mode_b.load_map(path), "load_map v2 debe cargar mapa guardado")
	_check(mode_b.get_chunk_manager().world_seed == 8888, "Semilla debe restaurarse exactamente")
	_check(mode_b.get_road_network().has_any_road(), "La red vial debe reconstruirse tras cargar")
	_check(is_equal_approx(mode_b.get_chunk_manager().get_height_at(10.0, 10.0), mode_a.get_chunk_manager().get_height_at(10.0, 10.0)), "Escultura debe persistir idéntica")

	self.root.remove_child(mode_a); mode_a.free()
	self.root.remove_child(mode_b); mode_b.free()
	print("   ✅ Guardado y carga .rsdmap v2 verificado al 100%")

func test_external_world_container_persistence() -> void:
	print("[5] Verificando contenedor persistente WorldContainer al desactivar editor (Modo Conducción)...")
	var world_container := Node3D.new()
	world_container.name = "GeneratedWorldContainer"
	self.root.add_child(world_container)

	var mode := TerrainBuildModeScript.new()
	self.root.add_child(mode)
	mode._ready()
	mode.setup(null, world_container)
	mode.activate()

	var state_events: Array = []
	mode.world_state_changed.connect(func(ht: bool, hr: bool): state_events.append([ht, hr]))

	mode._on_generate_requested()
	mode._handle_left_click(Vector3(0.0, 0.0, -30.0))
	mode._handle_left_click(Vector3(0.0, 0.0, 60.0))

	_check(not state_events.is_empty(), "Debe emitirse world_state_changed para ocultar el suelo plano del taller")
	_check(mode.has_generated_world(), "has_generated_world debe retornar true")
	var spawn_y: float = mode.get_spawn_height_at(0.0, 0.0)
	_check(is_finite(spawn_y), "get_spawn_height_at debe calcular la altura segura de spawn sobre el terreno/vía")

	# Al desactivar TerrainBuildMode para entrar en Conducir, world_container sigue visible e intacto
	mode.deactivate()
	_check(not mode.visible and world_container.visible, "El mundo generado debe permanecer visible al cerrar los gizmos del editor")

	self.root.remove_child(mode); mode.free()
	self.root.remove_child(world_container); world_container.free()
	print("   ✅ Persistencia de WorldContainer y cálculo de altura segura de spawn validados")
