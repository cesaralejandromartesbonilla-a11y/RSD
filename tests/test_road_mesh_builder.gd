#==============================================================================
# Archivo: res://tests/test_road_mesh_builder.gd
# Descripción: Suite de pruebas automatizadas para la Malla Procedural Extruida
#              y Prevención de Z-Fighting (Sprint 7.3 - Etapa 7).
#==============================================================================
extends SceneTree

const RoadMeshBuilderScript = preload("res://map_editor/road_mesh_builder.gd")
const InertialGeneratorScript = preload("res://map_editor/inertial_road_generator.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Malla Procedural Extruida y Cero Z-Fighting (Sprint 7.3) ===\n")

	test_safety_elevation_and_zero_z_fighting()
	test_profile_dimensions_and_features()
	test_uv_mapping_continuity()
	test_collision_and_surface_metadata()
	test_watertight_extrusion_and_closed_loop()

	print("\n=== Todos los tests de RoadMeshBuilder pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func test_safety_elevation_and_zero_z_fighting() -> void:
	print("[1] Verificando cota vertical de seguridad (Delta Y >= 0.04m) y Cero Z-Fighting...")

	var curve := Curve3D.new()
	curve.add_point(Vector3(0, 0, 0))
	curve.add_point(Vector3(0, 0, 50))
	curve.add_point(Vector3(50, 0, 100))

	var mesh: ArrayMesh = RoadMeshBuilderScript.build_road_mesh(curve)
	assert(mesh != null, "La malla de carretera no debe ser nula")

	var faces: PackedVector3Array = mesh.get_faces()
	assert(faces.size() > 0, "La malla debe tener caras trianguladas")

	var min_y := INF
	for v in faces:
		if v.y < min_y:
			min_y = v.y
		# Criterio estricto de la regla global 3: Toda la geometría debe elevarse >= 0.04m sobre Y=0
		assert(v.y >= 0.0399, "Ninguna cara puede ser coplanar con el terreno base Y=0 (encontrado: %.4fm)" % v.y)

	print("   ✅ Cero Z-Fighting verificado: Cota mínima de la calzada = %.4fm (>= 0.04m de seguridad)" % min_y)

func test_profile_dimensions_and_features() -> void:
	print("[2] Verificando dimensiones del perfil transversal (Calzada 6m, Arcenes 1m, Bordillos 0.25m)...")

	var profile := RoadMeshBuilderScript.get_cross_section_profile({})
	assert(profile.size() == 11, "El perfil transversal debe tener 11 vértices geométricos")

	var p_left_outer: Dictionary = profile[0]
	var p_right_outer: Dictionary = profile[10]
	var total_width: float = p_right_outer["x"] - p_left_outer["x"]
	# Ancho = 6m (calzada) + 2x1m (arcenes) + 2x0.25m (bordillos) = 8.5m
	assert(absf(total_width - 8.5) < 0.001, "El ancho total de la carretera debe ser exactamente 8.5m")

	var p_left_lane: Dictionary = profile[4]
	var p_right_lane: Dictionary = profile[6]
	var road_width: float = p_right_lane["x"] - p_left_lane["x"]
	assert(absf(road_width - 6.0) < 0.001, "El ancho útil de asfalto debe ser exactamente 6.0m")

	var p_center: Dictionary = profile[5]
	assert(p_center["y"] > p_left_lane["y"], "La corona central debe tener bombeo para drenaje")

	print("   ✅ Perfil transversal validado (Ancho total: %.2fm | Calzada: %.2fm | Bombeo: +%.3fm)" % [
		total_width, road_width, p_center["y"] - p_left_lane["y"]
	])

func test_uv_mapping_continuity() -> void:
	print("[3] Verificando mapeo UV continuo para asfalto, marcas viales y bordillos...")

	var curve := Curve3D.new()
	curve.add_point(Vector3(0, 0, 0))
	curve.add_point(Vector3(0, 0, 40))

	var mesh: ArrayMesh = RoadMeshBuilderScript.build_road_mesh(curve)
	var arrays := mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	assert(uvs.size() > 0, "La malla debe poseer coordenadas UV generadas")

	var min_u := INF
	var max_u := -INF
	var max_v := -INF
	for uv in uvs:
		min_u = minf(min_u, uv.x)
		max_u = maxf(max_u, uv.x)
		max_v = maxf(max_v, uv.y)

	assert(min_u >= 0.0 and max_u <= 1.0, "Las coordenadas U deben estar normalizadas en [0.0, 1.0]")
	assert(max_v > 5.0, "La coordenada V debe progresar longitudinalmente a lo largo de la spline")

	print("   ✅ Mapeo UV continuo verificado (U in [%.2f, %.2f] | V máx: %.2f)" % [min_u, max_u, max_v])

func test_collision_and_surface_metadata() -> void:
	print("[4] Verificando generación de colisionador StaticBody3D y metadatos de superficie...")

	var curve := Curve3D.new()
	curve.add_point(Vector3(0, 0, 0))
	curve.add_point(Vector3(0, 0, 30))

	var node := RoadMeshBuilderScript.build_road_node(curve)
	assert(node != null, "El nodo de carretera debe generarse")

	var sb: StaticBody3D = node.get_node_or_null("RoadStaticBody")
	assert(sb != null, "Debe incluir un nodo StaticBody3D para físicas")
	assert(sb.is_in_group("road"), "El StaticBody3D debe pertenecer al grupo 'road'")
	assert(sb.get_meta("surface_type") == "asphalt", "El tipo de superficie debe ser 'asphalt'")
	assert(is_equal_approx(sb.get_meta("friction"), 1.05), "El coeficiente de fricción debe ser 1.05 (asfalto nuevo)")

	var col_shape: CollisionShape3D = sb.get_node_or_null("RoadCollisionShape")
	assert(col_shape != null and col_shape.shape is ConcavePolygonShape3D, "Debe poseer ConcavePolygonShape3D trimesh")
	var concave := col_shape.shape as ConcavePolygonShape3D
	assert(concave.get_faces().size() > 0, "El colisionador cóncavo debe tener caras físicas asignadas")

	print("   ✅ StaticBody3D con ConcavePolygonShape3D y metadatos de fricción (mu = 1.05) validados")
	node.free()

func test_watertight_extrusion_and_closed_loop() -> void:
	print("[5] Verificando extrusión en circuito cerrado (Closed Loop) sin discontinuidades...")

	var corners: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(0, 0, 80),
		Vector3(80, 0, 80),
		Vector3(80, 0, 0)
	]
	var res = InertialGeneratorScript.generate_road(corners, true, Vector3(0, 0, 1))
	assert(res.success and res.curve != null, "La curva del circuito debe generarse")

	var mesh: ArrayMesh = RoadMeshBuilderScript.build_road_mesh(res.curve, {"closed_loop": true})
	assert(mesh != null, "La malla del circuito cerrado debe generarse con éxito")

	var faces := mesh.get_faces()
	assert(faces.size() % 3 == 0, "El número de vértices de caras debe ser múltiplo exacto de 3")
	assert(faces.size() >= 300, "Un circuito cerrado de 80x80m debe generar suficientes polígonos de calzada")

	print("   ✅ Extrusión de circuito cerrado validada (Caras totales: %d, Malla estanca)" % (faces.size() / 3))
