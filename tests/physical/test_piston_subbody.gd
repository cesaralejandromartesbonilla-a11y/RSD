## test_piston_subbody.gd
## Validación física empírica para Separación de Sub-Cuerpo en Pistones:
##   1. Bloque conectado solo a la punta de un pistón (UP) se separa en PistonHead_0 y sube con él.
##   2. Excepción de lazo cerrado: si el bloque superior también se conecta al chasis por un
##      bloque normal lateral, NO se separa (permanece unido al chasis principal).

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartConfig = preload("res://core/part_config.gd")
const PistonSubbodySolver = preload("res://core/piston_subbody_solver.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Test Físico Empírico: Separación de Sub-Cuerpo por Pistón ===")
	_test_closed_loop_exception()
	await _test_physical_subbody_lift()
	quit(0)

func _test_closed_loop_exception() -> void:
	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 0, 0))))
	assert(graph.add_part(PartConfig.make(9, Vector3i(3, 0, 0))))
	assert(graph.add_part(PartConfig.make(140, Vector3i(0, 3, 0), PartEnums.PartDirection.UP)))
	# Bloque encima de la punta del pistón (0, 6, 0) + puente lateral (3, 3, 0) -> (3, 6, 0) cerrando el lazo
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 6, 0))))
	assert(graph.add_part(PartConfig.make(9, Vector3i(3, 3, 0))))
	assert(graph.add_part(PartConfig.make(9, Vector3i(3, 6, 0))))

	var split := PistonSubbodySolver.partition_piston_subbodies(graph.get_all_configs(), graph)
	assert(split["piston_bodies"].is_empty(), "Con puente de bloque normal (lazo cerrado), NO debe separarse")
	print("   ✅ Excepción de lazo cerrado verificada: puente lateral mantiene el bloque unido al chasis")

func _test_physical_subbody_lift() -> void:
	var world := Node3D.new()
	root.add_child(world)

	var ground := StaticBody3D.new()
	var gcol := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(20.0, 1.0, 20.0)
	gcol.shape = gbox
	ground.add_child(gcol)
	ground.position = Vector3(0.0, -0.5, 0.0)
	world.add_child(ground)

	var graph := VehicleGraph.new()
	# Base pesada en Y=0, Pistón UP en Y=3, Bloque móvil en Y=6 (conectado SOLO al pistón)
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 0, 0))))
	assert(graph.add_part(PartConfig.make(9, Vector3i(3, 0, 0))))
	assert(graph.add_part(PartConfig.make(140, Vector3i(0, 3, 0), PartEnums.PartDirection.UP)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 6, 0))))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 9, 0))))

	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	assert(spawner.spawn_from_graph(graph, Vector3(0.0, 0.50, 0.0)))

	var phead: RigidBody3D = spawner.drive_controller.piston_actuators[0]["head"]
	assert(phead.get_child_count() >= 4, "PistonHead debe contener las colisiones/mallas de los 2 bloques superiores")

	for _s in range(15):
		await physics_frame
	var chassis_start_y: float = spawner.chassis.global_position.y
	var head_start_y: float = phead.global_position.y

	spawner.drive_controller.piston_override_cmd = 1.0
	for _e in range(60):
		await physics_frame

	var head_lift: float = phead.global_position.y - head_start_y
	var chassis_shift: float = absf(spawner.chassis.global_position.y - chassis_start_y)
	assert(head_lift > 0.30, "El sub-cuerpo de bloques debe elevarse con el pistón (ΔY=%.3fm)" % head_lift)
	assert(chassis_shift < 0.08, "El chasis base debe permanecer en el suelo (ΔY=%.3fm)" % chassis_shift)

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Separación de Sub-Cuerpo Móvil por Pistón")
	print("- Evento: Pistón (UP) estiró empujando 2 bloques conectados únicamente a su punta")
	print("- Qué pasó: Sub-cuerpo PistonHead subió ΔY=+%.2fm mientras chasis base varió ΔY=%.3fm" % [head_lift, chassis_shift])
	print("- Por qué pasó: PistonSubbodySolver aisló los bloques de la punta y los montó sobre PistonHead_0")
	print("================================================================================")
	world.queue_free()
