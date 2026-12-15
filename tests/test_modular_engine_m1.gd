## test_modular_engine_m1.gd
## Gate M1: Verifica catálogo 370..374, construcción visual sin errores,
## nodos animados ("Rotator", "Piston") y paso de eje coaxial por CRANKCASE (370).

extends SceneTree

const PartData = preload("res://core/part_data.gd")
const PartEnums = preload("res://core/part_enums.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")

func _init() -> void:
	print("\n=== RSD Gate M1: Motores de Combustión Modulares (Catálogo y Mallas) ===")

	# 1. Verificar nombres y propiedades en PartData
	for pt in [370, 371, 372, 373, 374]:
		assert(PartData.is_modular_engine_part(pt), "Pieza %d debe reconocerse como modular engine" % pt)
		var pname: String = PartData.get_part_name(pt)
		assert(not pname.begins_with("Pieza #"), "Falta nombre legible para %d" % pt)
		print("   • %d -> %s (masa=%.1f kg)" % [pt, pname, PartData.get_props(pt).mass])

	# 2. Instanciar visuales y verificar nodos clave
	var v_crank := PartMeshFactory.create_visual_node(PartConfig.make(370, Vector3i.ZERO), 0.5)
	assert(v_crank.has_node("CrankcaseFrame"), "370 debe tener CrankcaseFrame cúbico hueco")
	assert(v_crank.has_node("Rotator"), "370 debe tener Rotator para muñequilla")
	assert(v_crank.has_node("Port_fuel_in"), "370 debe tener Port_fuel_in")
	v_crank.free()

	var v_cyl := PartMeshFactory.create_visual_node(PartConfig.make(371, Vector3i.ZERO), 0.5)
	assert(v_cyl.has_node("Piston"), "371 debe tener nodo Piston animado")
	v_cyl.free()

	for pt in [372, 373, 374]:
		var v := PartMeshFactory.create_visual_node(PartConfig.make(pt, Vector3i.ZERO), 0.5)
		assert(v.get_child_count() > 0, "Pieza %d debe generar geometría" % pt)
		v.free()

	# 3. Verificar ensamblaje en VehicleGraph: CRANKCASE (370) con eje pasante + CYLINDER (371) + HEAD (372)
	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_ENGINE_CRANKCASE, Vector3i(0, 3, 0), 1, 0)))
	assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_AXIS_1X4, Vector3i(0, 3, 0), 1, 0, 7)),
		"Eje pasante debe atravesar el hueco de PART_ENGINE_CRANKCASE")
	assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_ENGINE_CYLINDER, Vector3i(0, 6, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_ENGINE_HEAD, Vector3i(0, 9, 0), 0, 0)))

	var islands: Array = graph.get_connected_components()
	assert(islands.size() == 1, "CRANKCASE + AXIS + CYLINDER + HEAD deben formar 1 isla conexa (obtenido %d)" % islands.size())
	print("   ✅ Ensamblaje monocilíndrico (370+371+372) con eje pasante verificado en 1 isla conexa")

	print("=== Gate M1 superado exitosamente ✅ ===\n")
	quit(0)
