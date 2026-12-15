## test_suspension_cardan.gd
## Validación física empírica para Suspensión de 4 Brazos + Cardán:
##   1. Transmisión real de par a través del cardán (sin necesitar un eje extra dentro de la suspensión).
##   2. Recorrido vertical elástico real sobre un bache físico (Generic6DOFJoint3D).
##   3. Articulación visible de los 4 brazos / MountOuter y giro del CardanRotator.

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Test Físico Empírico: Suspensión 4 Brazos + Cardán Activo ===")
	await _test_cardan_and_bump_travel()
	quit(0)

func _test_cardan_and_bump_travel() -> void:
	var world := Node3D.new()
	world.name = "SuspensionCardanWorld"
	root.add_child(world)

	# Suelo plano + bache físico de 0.14m de alto en Z=-4.0
	var ground := StaticBody3D.new()
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(24.0, 1.0, 40.0)
	gcol.shape = gbox
	ground.add_child(gcol)
	ground.position = Vector3(0.0, -0.5, -10.0)
	world.add_child(ground)

	var bump := StaticBody3D.new()
	var bcol := CollisionShape3D.new()
	var bbox := BoxShape3D.new()
	bbox.size = Vector3(12.0, 0.14, 1.2)
	bcol.shape = bbox
	bump.add_child(bcol)
	bump.position = Vector3(0.0, 0.07, -3.5)
	world.add_child(bump)

	var goal_area := Area3D.new()
	goal_area.collision_mask = 0xFFFFFFFF
	goal_area.monitoring = true
	var acol := CollisionShape3D.new()
	var abox := BoxShape3D.new()
	abox.size = Vector3(20.0, 5.0, 4.0)
	acol.shape = abox
	goal_area.add_child(acol)
	goal_area.position = Vector3(0.0, 1.5, -7.0)
	world.add_child(goal_area)

	# Vehículo: Motor V-Engine en (0, 3, 6) dir=1 -> Suspensión (3,3,6) y (-3,3,6) -> Ruedas en (6,3,6) y (-6,3,6)
	# SIN eje atravesando las suspensiones: el cardán transmite el par directamente!
	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 0, 0)))
	assert(graph.add_part(PartConfig.make(260, Vector3i(0, 3, 6), 1, 0))) # Motor V-Engine trasero
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7))) # Eje delantero estándar
	# Suspensiones traseras (izquierda y derecha) conectadas al motor SIN eje adicional
	assert(graph.add_part(PartConfig.make(39, Vector3i(-3, 3, 6), 1, 0)))
	assert(graph.add_part(PartConfig.make(39, Vector3i(3, 3, 6), 1, 0)))
	# Ruedas delanteras en ±3 y traseras en ±6 (acopladas a las suspensiones)
	assert(graph.add_part(PartConfig.make(135, Vector3i(-3, 3, -6), 1, 0)))
	assert(graph.add_part(PartConfig.make(135, Vector3i(3, 3, -6), 1, 0)))
	assert(graph.add_part(PartConfig.make(135, Vector3i(-6, 3, 6), 1, 0)))
	assert(graph.add_part(PartConfig.make(135, Vector3i(6, 3, 6), 1, 0)))

	assert(graph.get_connected_components().size() == 1, "Debe ser 1 sola isla conexa vía cardán de suspensión")

	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	assert(spawner.spawn_from_graph(graph, Vector3(0.0, 0.55, 2.0)), "VehicleSpawner falló")
	assert(spawner.drive_controller.suspension_animators.size() == 2,
		"Deben registrarse 2 animadores de suspensión (obtenido %d)" % spawner.drive_controller.suspension_animators.size())
	assert(spawner.drive_controller.powertrain_result.powered_wheel_indices.size() == 2,
		"Las 2 ruedas traseras deben recibir par vía cardán (obtenido %d)" % spawner.drive_controller.powertrain_result.powered_wheel_indices.size())

	spawner.drive_controller.control_override_active = true
	spawner.drive_controller.override_throttle = 1.0

	var s_entry: Dictionary = spawner.drive_controller.suspension_animators[0]
	var s_vis: Node3D = s_entry["vis"]
	var outer_name: String = "MountOuter" if bool(s_entry.get("outer_is_pos_z", true)) else "MountInner"
	var outer := s_vis.get_node(outer_name) as Node3D
	var cardan := s_vis.get_node("CardanPivot/CardanRotator") as Node3D
	var min_y: float = 999.0
	var max_y: float = -999.0
	var reached_goal := false

	for _t in range(360):
		var yaw: float = spawner.chassis.global_transform.basis.get_euler().y
		spawner.drive_controller.override_steer = clampf(-yaw * 0.8 - spawner.chassis.global_position.x * 0.05, -0.25, 0.25)
		await physics_frame
		min_y = minf(min_y, outer.position.y)
		max_y = maxf(max_y, outer.position.y)
		if goal_area.overlaps_body(spawner.chassis):
			reached_goal = true
			break

	var susp_travel: float = max_y - min_y
	assert(susp_travel > 0.015, "La suspensión debe tener recorrido vertical visible (Δy=%.4fm)" % susp_travel)
	assert(absf(cardan.rotation.z) > 0.1, "El cardán debe girar con la tracción (rot.z=%.2f)" % cardan.rotation.z)

	if reached_goal:
		print("================================================================================")
		print("[TEST-FISICO:EXITO] Suspensión 4 Brazos + Cardán Transmisor y Elástico")
		print("- Evento: Vehículo sin eje trasero extra transmitió par por el cardán y superó bache de 0.14m")
		print("- Qué pasó: Recorrido vertical Δy=%.3fm, Rotación cardán=%.2f rad, Posición Z=%.2fm" % [
			susp_travel, cardan.rotation.z, spawner.chassis.global_position.z
		])
		print("- Por qué pasó: PowertrainSolver propagó par por el cardán, Generic6DOFJoint3D permitió muelle vertical y DriveController articuló los 4 brazos")
		print("================================================================================")
	else:
		print("[TEST-FISICO:FALLO] No cruzó sensor Area3D (Z=%.2fm, Δy=%.3fm)" % [spawner.chassis.global_position.z, susp_travel])
		world.queue_free()
		quit(1)
		return

	world.queue_free()
