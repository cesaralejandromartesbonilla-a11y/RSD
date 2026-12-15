## test_brakes_and_engine_brake.gd
## Validación física empírica:
##   1. Sin frenos cableados: al frenar actúa solo el freno motor / caja de cambios (frenado suave).
##   2. Con PART_BRAKE_2 (236) montado en el eje y cableado con InputBus ("brake"):
##      frena con mucha mayor fuerza y detiene el vehículo mucho antes.

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const InputSystem = preload("res://core/input_system.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Test Físico Empírico: Freno Motor vs Frenos Cableados ===")
	var dist_unwired: float = await _measure_braking_distance(false)
	var dist_wired: float = await _measure_braking_distance(true)
	assert(dist_wired < dist_unwired * 0.75,
		"Freno cableado debe detener mucho antes que freno motor (wired=%.2fm vs engine=%.2fm)" % [dist_wired, dist_unwired])
	print("================================================================================")
	print("[TEST-FISICO:EXITO] Freno Motor por Defecto vs Freno Dedicado Cableado")
	print("- Evento: Comparación de frenado tras acelerar 2.5s con PART_BRAKE_2 (236) en el eje")
	print("- Qué pasó: Distancia sin cablear (solo freno motor)=%.2fm vs Distancia cableado=%.2fm" % [dist_unwired, dist_wired])
	print("- Por qué pasó: VehicleSpawner solo activa el torque de freno (1400 Nm) si PART_BRAKE_2 tiene cable 'brake' en InputBus")
	print("================================================================================")
	quit(0)

func _measure_braking_distance(wire_brake: bool) -> float:
	var world := Node3D.new()
	root.add_child(world)

	var ground := StaticBody3D.new()
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(24.0, 1.0, 120.0)
	gcol.shape = gbox
	ground.add_child(gcol)
	ground.position = Vector3(0.0, -0.5, -40.0)
	world.add_child(ground)

	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 0, 0)))
	assert(graph.add_part(PartConfig.make(260, Vector3i(0, 3, 6), 1, 0)))
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7)))
	assert(graph.add_part(PartConfig.make(172, Vector3i(0, 3, 6), 1, 0, 13)))
	# Freno de disco 236 montado en el eje trasero en (3, 3, 6)
	assert(graph.add_part(PartConfig.make(236, Vector3i(3, 3, 6), 1, 0)))
	for wx in [-3, 3]:
		assert(graph.add_part(PartConfig.make(135, Vector3i(wx, 3, -6), 1, 0)))
	for wx_r in [-6, 6]:
		assert(graph.add_part(PartConfig.make(135, Vector3i(wx_r, 3, 6), 1, 0)))

	if wire_brake:
		var bus := graph.get_input_bus()
		bus.add_wire(InputSystem.InputWire.new("brake", Vector3i(3, 3, 6), "brake", false, 1.0))

	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	assert(spawner.spawn_from_graph(graph, Vector3(0.0, 0.55, 2.0)))

	spawner.drive_controller.control_override_active = true
	spawner.drive_controller.override_throttle = 1.0
	spawner.drive_controller.override_brake = false

	for _t in range(150): # Acelerar 2.5s
		var yaw: float = spawner.chassis.global_transform.basis.get_euler().y
		spawner.drive_controller.override_steer = clampf(-yaw * 0.8 - spawner.chassis.global_position.x * 0.05, -0.25, 0.25)
		await physics_frame

	var brake_start_z: float = spawner.chassis.global_position.z
	spawner.drive_controller.override_throttle = 0.0
	spawner.drive_controller.override_brake = true
	for _b in range(120): # Frenar 2.0s
		await physics_frame
	var brake_end_z: float = spawner.chassis.global_position.z
	var dist: float = absf(brake_end_z - brake_start_z)
	world.queue_free()
	return dist
