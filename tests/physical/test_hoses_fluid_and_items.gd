## test_hoses_fluid_and_items.gd
## Gate 3.1 + 3.2 — Validación empírica para Sistema de Mangueras y Conductos Flexibles:
##   1. HoseMeshBuilder: curva Curve3D con catenaria gravitatoria, malla tubular y 2 acoples metálicos.
##   2. HoseTool: validación de compatibilidad por tipo/color de puerto y conexión en VehicleGraph.
##   3. BlueprintManager: persistencia "hose_links" en .rsd v2.
##   4. HoseNetworkSolver + VehicleSpawner: flujo de fluidos, transporte de ítems entre máquinas
##      no alineadas (360 -> 362) y renderizado de HoseVisual en vehículo físico.

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const PartPortSpec = preload("res://core/part_port_spec.gd")
const HoseMeshBuilder = preload("res://core/meshes/hose_mesh_builder.gd")
const HoseTool = preload("res://building/hose_tool.gd")
const HoseNetworkSolver = preload("res://core/hose_network_solver.gd")
const BlueprintManager = preload("res://core/blueprint_manager.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

class MockMachine extends Node:
	var items: Array[String] = []
	func push_input_item(item: Variant) -> bool:
		items.append(str(item))
		return true
	func pop_output_item() -> Variant:
		if items.is_empty():
			return null
		return items.pop_front()

func _init() -> void:
	print("\n=== RSD Gate 3.1 & 3.2: Mangueras y Conductos Flexibles ===")
	_test_catenary_mesh_and_couplers()
	_test_hose_tool_persistence_and_network()
	await _test_physical_vehicle_with_hoses()
	quit(0)

func _test_catenary_mesh_and_couplers() -> void:
	print("[1] Verificando malla tubular Curve3D con catenaria y acoples metálicos...")
	var vis := HoseMeshBuilder.build_hose_visual(
		Vector3(0.0, 1.0, 0.0), Vector3.LEFT,
		Vector3(2.0, 1.0, 1.0), Vector3.RIGHT,
		PartPortSpec.PortType.FLUID_FUEL
	)
	assert(vis.has_node("HoseTube"), "Debe generar malla tubular HoseTube")
	assert(vis.has_node("Coupler_0") and vis.has_node("Coupler_1"), "Debe tener 2 acoples metálicos")
	var curve := vis.get_meta("hose_curve") as Curve3D
	assert(curve != null, "Debe almacenar Curve3D")
	var mid_pt := curve.sample_baked(curve.get_baked_length() * 0.5)
	assert(mid_pt.y < 1.0, "La catenaria debe pandear por gravedad (mid.y=%.3f < 1.0)" % mid_pt.y)
	vis.free()
	print("   ✅ Malla tubular Curve3D, catenaria (mid.y=%.3f) y 2 acoples verificados" % mid_pt.y)

func _test_hose_tool_persistence_and_network() -> void:
	print("[2] Verificando HoseTool (compatibilidad), persistencia .rsd y transporte ITEM_DUCT...")
	var graph := VehicleGraph.new()
	var eng_a := PartConfig.make(58, Vector3i(0, 3, 0), 0, 0)   # Combustión (FLUID_FUEL)
	var eng_b := PartConfig.make(260, Vector3i(0, 3, 3), 0, 0)  # V-Engine (FLUID_FUEL)
	var ext := PartConfig.make(360, Vector3i(3, 3, 0), 0, 0)    # Extractor (ITEM_DUCT)
	var fur := PartConfig.make(362, Vector3i(6, 3, 6), 0, 0)    # Horno no alineado (ITEM_DUCT)
	assert(graph.add_part(eng_a))
	assert(graph.add_part(eng_b))
	assert(graph.add_part(ext))
	assert(graph.add_part(fur))

	var tool := HoseTool.new()
	# Intentar conectar FLUID_FUEL con ITEM_DUCT -> debe rechazar
	assert(tool.handle_part_click(graph, eng_a)["ok"])
	var bad_res := tool.handle_part_click(graph, ext)
	assert(not bad_res["ok"], "No debe permitir conectar puertos incompatibles")

	# Conectar FLUID_FUEL <-> FLUID_FUEL
	assert(tool.handle_part_click(graph, eng_a)["ok"])
	assert(tool.handle_part_click(graph, eng_b)["ok"])

	# Conectar ITEM_DUCT <-> ITEM_DUCT (máquinas no alineadas)
	assert(tool.handle_part_click(graph, ext)["ok"])
	assert(tool.handle_part_click(graph, fur)["ok"])
	assert(graph.hose_links.size() == 2, "Debe haber 2 enlaces de manguera")

	# Guardar y recargar .rsd
	assert(BlueprintManager.save_blueprint("Test_Hoses_V2", graph))
	var graph2 := VehicleGraph.new()
	assert(BlueprintManager.load_blueprint("Test_Hoses_V2", graph2))
	assert(graph2.hose_links.size() == 2, "El .rsd debe preservar hose_links al recargar")

	# Resolver red de fluidos y transportar ítem por ducto curvo
	var typed: Array[PartConfig] = []
	for c in graph2.get_all_configs():
		typed.append(c)
	var net := HoseNetworkSolver.solve(typed, graph2.hose_links)
	assert(net.fluid_routes.size() == 1, "Debe haber 1 ruta de fluido")
	assert(net.item_routes.size() == 1, "Debe haber 1 ruta ITEM_DUCT")

	var m_ext := MockMachine.new()
	m_ext.items.append("iron_ore")
	var m_fur := MockMachine.new()
	var moved := HoseNetworkSolver.step_item_ducts(net.item_routes, {
		ext.position: m_ext,
		fur.position: m_fur,
	})
	assert(moved == 1 and m_fur.items == ["iron_ore"], "El ítem debe transferirse por el ducto curvo")
	m_ext.free()
	m_fur.free()
	print("   ✅ Compatibilidad por color, persistencia .rsd y transferencia ITEM_DUCT verificados")

func _test_physical_vehicle_with_hoses() -> void:
	print("[3] Verificando instanciación física de HoseVisual en vehículo real...")
	var world := Node3D.new()
	root.add_child(world)

	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 1, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(58, Vector3i(0, 6, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(260, Vector3i(0, 6, 3), 0, 0)))
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, -3), 1, 0, 7)))
	for wx in [-3, 3]:
		assert(graph.add_part(PartConfig.make(26, Vector3i(wx, 3, -3), 1, 0)))
	assert(graph.add_hose_link(Vector3i(0, 6, 0), "fuel_in", Vector3i(0, 6, 3), "fuel_in", PartPortSpec.PortType.FLUID_FUEL))

	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	assert(spawner.spawn_from_graph(graph, Vector3(0.0, 1.0, 0.0)))
	await physics_frame

	var hose_count: int = 0
	for ch in spawner.chassis.get_children():
		if ch.name == "HoseVisual":
			hose_count += 1
	assert(hose_count == 1, "El chasis debe contener 1 HoseVisual")

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Sistema de Mangueras y Conductos Flexibles")
	print("- Evento: Manguera FLUID_FUEL conectada en vehículo físico y ducto ITEM_DUCT entre máquinas")
	print("- Qué pasó: HoseVisual generado con Curve3D catenaria, 2 acoples metálicos e ítem 'iron_ore' transferido")
	print("- Por qué pasó: HoseMeshBuilder extruyó la curva, BlueprintManager persistió hose_links y HoseNetworkSolver resolvió las rutas")
	print("================================================================================")
	world.queue_free()
