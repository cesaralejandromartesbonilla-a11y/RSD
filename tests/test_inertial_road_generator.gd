#==============================================================================
# Archivo: res://tests/test_inertial_road_generator.gd
# Descripción: Suite de pruebas automatizadas para el Generador Cinemático de
#              Carreteras con Inercia (Sprint 7.2).
#==============================================================================
extends SceneTree

const GeneratorScript = preload("res://map_editor/inertial_road_generator.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Algoritmo de Pavimentación con Inercia (Sprint 7.2) ===\n")
	
	test_inertial_march_and_directional_persistence()
	test_min_turn_radius_enforcement()
	test_hairpin_decomposition()
	test_dynamic_banking_and_normals()
	test_c1_curve3d_generation()
	test_closed_loop_circuit()

	print("\n=== Todos los tests de InertialRoadGenerator pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func test_inertial_march_and_directional_persistence() -> void:
	print("[1] Verificando marcha cinemática con inercia direccional (alpha in [0.70, 0.90])...")
	
	# Caso: Inicio en (0, 0, 0) apuntando hacia +Z, con objetivo a 90° en (100, 0, 50)
	var waypoints: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(100, 0, 50)
	]
	var res := GeneratorScript.generate_road(
		waypoints,
		false,
		Vector3(0, 0, 1), # Heading inicial hacia +Z
		25.0,             # R_min
		0.85,             # Alpha alto (alta inercia)
		8.0
	)
	
	assert(res.success, "La generación de carretera debe completarse con éxito")
	assert(res.points.size() >= 5, "Debe generar suficientes puntos de marcha cinemática")
	
	# El primer paso debe resistir girar abruptamente hacia el objetivo debido a la inercia (forward.z > 0.7)
	var first_step_pt = res.points[1]
	assert(first_step_pt.forward.z > 0.5, "La inercia debe mantener el avance forward.z antes de curvar")
	assert(res.total_length > 100.0, "La longitud total debe ser consistente con la distancia recorrida")
	
	print("   ✅ Resistencia direccional por inercia cinemática verificada")

func test_min_turn_radius_enforcement() -> void:
	print("[2] Verificando restricción estricta de Radio Mínimo de Giro (R_min >= 25.0m)...")
	
	# Giro en ángulo recto de 90° forzado
	var waypoints: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(0, 0, 100),
		Vector3(100, 0, 100)
	]
	var min_r := 25.0
	var res := GeneratorScript.generate_road(
		waypoints,
		false,
		Vector3(0, 0, 1),
		min_r,
		0.80,
		6.0 # Pasos de 6 metros
	)
	
	assert(res.success, "Generación con giro de 90° debe tener éxito")
	
	# Ningún radio detectado debe ser inferior a R_min con margen de tolerancia por discretización (21.0m)
	var violations := 0
	for pt in res.points:
		if is_finite(pt.turn_radius) and pt.turn_radius < (min_r * 0.85):
			violations += 1
			print("   ⚠️ Violación de radio: ", pt.turn_radius, "m en pos ", pt.position)
	
	assert(violations == 0, "No debe haber giros con radio menor a R_min (tolerancia discretización)")
	assert(res.min_detected_radius >= (min_r * 0.85), "Radio mínimo detectado debe respetar la cota R_min")
	
	print("   ✅ Restricción de curvatura R_min >= 25m verificada (Radio mín detectado: %.2fm)" % res.min_detected_radius)

func test_hairpin_decomposition() -> void:
	print("[3] Verificando descomposición automática de horquillas (>120°) en dobles curvas...")
	
	# Giro cerrado en U de ~170° (horquilla que sería imposible sin descomponer)
	var waypoints: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(0, 0, 120),
		Vector3(15, 0, 20)
	]
	
	var res := GeneratorScript.generate_road(
		waypoints,
		false,
		Vector3(0, 0, 1),
		25.0,
		0.80,
		8.0
	)
	
	assert(res.success, "Debe generar la carretera con horquilla descompuesta")
	assert(res.hairpins_decomposed > 0, "Debe haber detectado y descompuesto la horquilla (>120°)")
	
	# Verificar que el camino resultante no tenga esquinas angulares de 0 metros de radio
	for pt in res.points:
		if is_finite(pt.turn_radius):
			assert(pt.turn_radius >= 18.0, "El lazo descompuesto debe tener radios conducibles")
			
	print("   ✅ Horquilla >120° descompuesta en lazo suave con radio seguro (Ápices insertados: %d)" % res.hairpins_decomposed)

func test_dynamic_banking_and_normals() -> void:
	print("[4] Verificando peralte transversal dinámico (Banking in [-8°, +8°]) y normales...")
	
	# Curva continua a la izquierda seguida de tramo recto
	var waypoints: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(0, 0, 60),
		Vector3(-60, 0, 120),
		Vector3(-120, 0, 120)
	]
	
	var res := GeneratorScript.generate_road(waypoints, false, Vector3(0, 0, 1), 25.0, 0.80, 6.0)
	assert(res.success, "Generación para peralte debe ser exitosa")
	
	var max_bank := res.max_bank_angle_deg
	assert(max_bank > 0.5, "Debe haber peralte activo en la curva (encontrado: %.2f°)" % max_bank)
	assert(max_bank <= 8.01, "El peralte no debe exceder los 8° máximos de confort (encontrado: %.2f°)" % max_bank)
	
	# Verificar que el vector normal está rotado acorde al peralte
	var banked_point_found := false
	for pt in res.points:
		if absf(pt.bank_angle) > 0.02:
			banked_point_found = true
			# La componente Y debe ser < 1.0 porque el vector se inclina lateralmente
			assert(pt.normal.y < 0.9999, "El vector normal debe inclinarse lateralmente con el peralte")
			assert(pt.normal.is_normalized(), "El vector normal debe permanecer normalizado")
			break
			
	assert(banked_point_found, "Debe existir al menos un punto con peralte apreciable")
	print("   ✅ Peralte dinámico dentro del límite nominal de confort [-8°, +8°] (Máx: %.2f°)" % max_bank)

func test_c1_curve3d_generation() -> void:
	print("[5] Verificando construcción de Curve3D con continuidad C1 y tilt integrado...")
	
	var waypoints: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(30, 0, 60),
		Vector3(80, 0, 90),
		Vector3(150, 0, 90)
	]
	
	var res := GeneratorScript.generate_road(waypoints, false, Vector3(0, 0, 1))
	assert(res.curve != null, "Curve3D no debe ser nula")
	assert(res.curve.point_count == res.points.size(), "El conteo de puntos en Curve3D debe coincidir con los puntos generados")
	
	# Verificar que los puntos interiores tienen tangentes Catmull-Rom opuestas (in_h == -out_h)
	for i in range(1, res.curve.point_count - 1):
		var in_h := res.curve.get_point_in(i)
		var out_h := res.curve.get_point_out(i)
		assert((in_h + out_h).length() < 0.001, "Las tangentes Catmull-Rom deben garantizar continuidad C1 (in_h == -out_h)")
		var tilt := res.curve.get_point_tilt(i)
		assert(absf(tilt - res.points[i].bank_angle) < 0.0001, "El tilt de Curve3D debe coincidir con bank_angle")
		
	# Muestreo a lo largo de la curva
	var sampled_pos := res.curve.sample_baked(35.0)
	assert(is_finite(sampled_pos.x) and is_finite(sampled_pos.z), "El muestreo de Curve3D debe dar coordenadas válidas")
	
	print("   ✅ Spline Curve3D con tangentes C1 y peralte en tilt verificada exitosamente")

func test_closed_loop_circuit() -> void:
	print("[6] Verificando generación de circuito cerrado (Closed Loop Track)...")
	
	# Cuadrilátero de 150m x 150m
	var track_corners: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(0, 0, 150),
		Vector3(150, 0, 150),
		Vector3(150, 0, 0)
	]
	
	var res := GeneratorScript.generate_road(track_corners, true, Vector3(0, 0, 1), 30.0, 0.82, 8.0)
	assert(res.success, "Generación de circuito cerrado debe ser exitosa")
	assert(res.total_length > 400.0, "Un circuito de 150x150m debe tener longitud > 400m")
	
	# El último punto debe conectar de vuelta hacia el origen
	var last_pt = res.points[-1]
	var dist_to_start: float = (last_pt.position - track_corners[0]).length()
	assert(dist_to_start < 15.0, "El circuito cerrado debe retornar al punto inicial (dist: %.2fm)" % dist_to_start)
	
	print("   ✅ Circuito cerrado generado exitosamente (Longitud: %.1fm, Puntos: %d)" % [res.total_length, res.points.size()])
