## test_tank_tracks_terrain.gd
## Gate 2.2 — Validación física empírica de Orugas Todoterreno (PART_TANK_TRACKS / 152 / 349):
##   1. Compuesto "track" en PartData para 152, 193 (tractor) y 310.
##   2. Multiplicadores SurfaceMaterialDetector.TIRE_SURFACE_MULT ("track" > "street" en barro/tierra/hierba, < 1.0 en asfalto).
##   3. Giro diferencial (skid steering) real en el sitio con throttle=0.0, steer=1.0 y bandas TankTrackVisual.

extends SceneTree

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const SurfaceMaterialDetector = preload("res://driving/surface_material_detector.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Gate 2.2: Orugas Todoterreno y Compuesto 'track' ===")
	_test_track_compound_and_surface_mult()
	await _test_physical_skid_steering()
	quit(0)

func _test_track_compound_and_surface_mult() -> void:
	print("[1] Verificando compuesto 'track' y matriz TIRE_SURFACE_MULT...")
	for pt in [152, 193, 310]:
		assert(PartData.get_wheel_compound(pt) == "track", "Pieza %d debe usar compuesto 'track'" % pt)

	var track_mud := SurfaceMaterialDetector.get_tire_surface_multiplier("track", "mud")
	var street_mud := SurfaceMaterialDetector.get_tire_surface_multiplier("street", "mud")
	var track_asphalt := SurfaceMaterialDetector.get_tire_surface_multiplier("track", "asphalt")
	assert(track_mud > street_mud, "Oruga debe tener mayor tracción en barro que street (%.2f vs %.2f)" % [track_mud, street_mud])
	assert(track_asphalt < 1.0, "Oruga debe tener penalización en asfalto (%.2f < 1.0)" % track_asphalt)
	print("   ✅ Compuesto 'track' validado: mud=%.2f (> street %.2f), asphalt=%.2f" % [track_mud, street_mud, track_asphalt])

func _test_physical_skid_steering() -> void:
	print("[2] Ejecutando prueba física empírica de skid steering (giro en sitio)...")
	var world := Node3D.new()
	world.name = "TankTrackTestWorld"
	root.add_child(world)

	var ground := StaticBody3D.new()
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(30.0, 1.0, 30.0)
	gcol.shape = gbox
	ground.add_child(gcol)
	ground.position = Vector3(0.0, -0.5, 0.0)
	ground.set_meta("surface_type", "mud")
	world.add_child(ground)

	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 0, 0)))
	assert(graph.add_part(PartConfig.make(349, Vector3i(0, 6, 0), 0, 0))) # Módulo giro tanque
	assert(graph.add_part(PartConfig.make(260, Vector3i(0, 3, 6), 1, 0))) # V-Engine trasero
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7)))
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, 6), 1, 0, 7)))
	for wx in [-3, 3]:
		assert(graph.add_part(PartConfig.make(152, Vector3i(wx, 3, -6), 1, 0)))
		assert(graph.add_part(PartConfig.make(152, Vector3i(wx, 3, 6), 1, 0)))

	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	assert(spawner.spawn_from_graph(graph, Vector3(0.0, 0.55, 0.0)), "VehicleSpawner falló con orugas")
	assert(spawner.drive_controller.skid_steering_enabled, "skid_steering_enabled debe activarse")
	assert(spawner.drive_controller.chain_visuals.size() == 2, "Debe envolver ambos lados con 2 TankTrackVisual")

	# Asentar sobre el suelo y medir giro en sitio con throttle=0.0, steer=1.0
	for _s in range(15):
		await physics_frame
	var start_yaw: float = spawner.chassis.global_transform.basis.get_euler().y
	spawner.drive_controller.control_override_active = true
	spawner.drive_controller.override_throttle = 0.0
	spawner.drive_controller.override_steer = 1.0
	for _t in range(150):
		await physics_frame
	var end_yaw: float = spawner.chassis.global_transform.basis.get_euler().y
	var delta_yaw: float = absf(wrapf(end_yaw - start_yaw, -PI, PI))
	assert(delta_yaw > 0.10, "Las orugas deben girar el chasis sobre su eje (Δyaw=%.3f rad)" % delta_yaw)

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Orugas Todoterreno y Skid Steering (152 + 349)")
	print("- Evento: Vehículo con 2 bandas de oruga giró sobre su eje con throttle=0.0, steer=1.0")
	print("- Qué pasó: Rotación Δyaw=%.2f rad (%.1f°) en barro (surface=mud)" % [delta_yaw, rad_to_deg(delta_yaw)])
	print("- Por qué pasó: DriveController aplicó velocidades opuestas en ruedas izq/der con compuesto 'track'")
	print("================================================================================")
	world.queue_free()
