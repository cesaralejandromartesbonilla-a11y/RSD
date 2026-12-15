## test_modular_fluid_tank.gd
## Verifica Tanque de Fluidos Modular (375, agua):
##   1. Catálogo, malla visual (WaterCore + Port_water_io) y puerto FLUID_WATER.
##   2. Capacidad modular compartida entre bloques vecinos (TankCluster = N * 100 L).
##   3. Conexión de tubería de agua con HoseTool y persistencia .rsd.

extends SceneTree

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const FluidTankSolver = preload("res://core/fluid_tank_solver.gd")
const HoseTool = preload("res://building/hose_tool.gd")
const BlueprintManager = preload("res://core/blueprint_manager.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")

func _init() -> void:
	print("\n=== RSD Test: Tanque de Fluidos Modular (Agua) y Tuberías ===")

	assert(PartData.is_fluid_tank(375), "375 debe ser reconocido como tanque modular")
	assert(PartData.get_part_name(375) == "Tanque Fluido Modular")

	var vis := PartMeshFactory.create_visual_node(PartConfig.make(375, Vector3i.ZERO), 0.5)
	assert(vis.has_node("WaterCore"), "Debe tener núcleo translúcido de agua WaterCore")
	assert(vis.has_node("Port_water_io"), "Debe tener boquilla Port_water_io")
	vis.free()

	# 3 tanques vecinos (en L) + 1 tanque separado
	var configs: Array[PartConfig] = [
		PartConfig.make(375, Vector3i(0, 3, 0)),
		PartConfig.make(375, Vector3i(3, 3, 0)),
		PartConfig.make(375, Vector3i(3, 6, 0)),
		PartConfig.make(375, Vector3i(12, 3, 0)),
	]
	var clusters := FluidTankSolver.solve_clusters(configs)
	assert(clusters.size() == 2, "Deben formarse 2 clusters (3 vecinos + 1 separado)")
	var cap_a: float = clusters[0].capacity_liters
	var cap_b: float = clusters[1].capacity_liters
	assert((is_equal_approx(cap_a, 300.0) and is_equal_approx(cap_b, 100.0)) or (is_equal_approx(cap_b, 300.0) and is_equal_approx(cap_a, 100.0)),
		"Capacidades esperadas: 300 L y 100 L")

	var big_cluster := clusters[0] if cap_a > cap_b else clusters[1]
	assert(big_cluster.fluid_type == "water", "Fluido inicial debe ser agua")
	assert(big_cluster.consume(120.0), "Debe permitir consumir 120 L del cluster de 300 L")
	assert(is_equal_approx(big_cluster.current_liters, 180.0), "Debe quedar 180 L compartidos")
	print("   ✅ Capacidad modular compartida verificada (3 bloques = 300 L de agua)")

	# Tubería de agua entre tanques separados usando HoseTool + .rsd
	var graph := VehicleGraph.new()
	assert(graph.add_part(configs[0]))
	assert(graph.add_part(configs[3]))
	var tool := HoseTool.new()
	assert(tool.handle_part_click(graph, configs[0])["ok"])
	assert(tool.handle_part_click(graph, configs[3])["ok"])
	assert(graph.hose_links.size() == 1, "Debe enlazar tubería de agua entre tanques")

	assert(BlueprintManager.save_blueprint("Test_WaterTank_V2", graph))
	var g2 := VehicleGraph.new()
	assert(BlueprintManager.load_blueprint("Test_WaterTank_V2", g2))
	assert(g2.hose_links.size() == 1, "El .rsd debe preservar la tubería de agua")
	print("   ✅ Tubería de agua y persistencia .rsd verificadas")

	print("=== Test de Tanque Modular y Tuberías pasado al 100% ✅ ===\n")
	quit(0)
