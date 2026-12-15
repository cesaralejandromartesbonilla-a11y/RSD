## test_piston_actuator.gd
## Validación física empírica para Pistones Hidráulicos (92, 139, 140) y Panel Config:
##   1. Persistencia de part_settings (extend_key, retract_key, stroke_m) en .rsd.
##   2. Extensión física real (piston_override_cmd = 1.0) levantando el chasis del suelo.
##   3. Retracción física real (piston_override_cmd = -1.0) y animación del vástago PistonRod.

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartConfig = preload("res://core/part_config.gd")
const BlueprintManager = preload("res://core/blueprint_manager.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Test Físico Empírico: Pistones Hidráulicos y Configuración por Bloque ===")
	_test_settings_persistence()
	await _test_physical_piston_lift()
	_test_articulated_piston_joints()
	quit(0)

func _test_settings_persistence() -> void:
	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(140, Vector3i(0, 0, 0), PartEnums.PartDirection.DOWN, 0)))
	graph.set_part_setting(Vector3i(0, 0, 0), "extend_key", "R")
	graph.set_part_setting(Vector3i(0, 0, 0), "retract_key", "F")
	graph.set_part_setting(Vector3i(0, 0, 0), "stroke_m", 0.60)

	assert(BlueprintManager.save_blueprint("Test_Piston_Settings_V2", graph))
	var g2 := VehicleGraph.new()
	assert(BlueprintManager.load_blueprint("Test_Piston_Settings_V2", g2))
	var loaded := g2.get_part_settings(Vector3i(0, 0, 0))
	assert(str(loaded.get("extend_key", "")) == "R", "extend_key debe persistir como 'R'")
	assert(str(loaded.get("retract_key", "")) == "F", "retract_key debe persistir como 'F'")
	assert(is_equal_approx(float(loaded.get("stroke_m", 0.0)), 0.60), "stroke_m debe persistir como 0.60")
	print("   ✅ Configuración de pistón (R/F, 0.60m) guardada y recargada en .rsd")

func _test_physical_piston_lift() -> void:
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
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(3, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(140, Vector3i(0, 0, 0), PartEnums.PartDirection.DOWN, 0)))
	assert(graph.add_part(PartConfig.make(140, Vector3i(3, 0, 0), PartEnums.PartDirection.DOWN, 0)))
	graph.set_part_setting(Vector3i(0, 0, 0), "extend_key", "R")
	graph.set_part_setting(Vector3i(0, 0, 0), "retract_key", "F")
	graph.set_part_setting(Vector3i(0, 0, 0), "stroke_m", 0.60)
	graph.set_part_setting(Vector3i(3, 0, 0), "stroke_m", 0.60)

	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	assert(spawner.spawn_from_graph(graph, Vector3(0.0, 0.40, 0.0)))
	assert(spawner.drive_controller.piston_actuators.size() == 2, "Debe registrar 2 actuadores de pistón")
	assert(int(spawner.drive_controller.piston_actuators[0]["extend_code"]) == KEY_R, "Debe leer tecla mapeada 'R'")

	for _s in range(20):
		await physics_frame
	var base_y: float = spawner.chassis.global_position.y
	var rod_node: Node3D = spawner.drive_controller.piston_actuators[0]["rod"]
	var rod_base_y: float = rod_node.position.y

	# 1. Estirar pistones -> debe levantar el chasis del suelo
	spawner.drive_controller.piston_override_cmd = 1.0
	for _e in range(60):
		await physics_frame
	var lifted_y: float = spawner.chassis.global_position.y
	var rod_ext_y: float = rod_node.position.y
	var phead_node: RigidBody3D = spawner.drive_controller.piston_actuators[0]["head"]
	print("   [debug] chassis base_y=%.3f -> lifted_y=%.3f | phead_y=%.3f | rod_y=%.3f->%.3f" % [
		base_y, lifted_y, phead_node.global_position.y, rod_base_y, rod_ext_y
	])
	var lift_delta: float = lifted_y - base_y
	assert(lift_delta > 0.15, "El pistón debe levantar el chasis (ΔY=%.3fm)" % lift_delta)
	assert(rod_ext_y > rod_base_y + 0.15, "El vástago PistonRod debe extenderse visualmente")

	# 2. Retraer pistones -> el chasis debe volver a bajar
	spawner.drive_controller.piston_override_cmd = -1.0
	for _r in range(60):
		await physics_frame
	var retracted_y: float = spawner.chassis.global_position.y
	assert(retracted_y < lifted_y - 0.10, "Al retraer el chasis debe descender")

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Actuadores Lineales de Pistón (140) y Teclas Configurables")
	print("- Evento: 2 pistones apuntando hacia abajo (DOWN) estiraron y levantaron el chasis")
	print("- Qué pasó: Elevación ΔY=+%.2fm (vástago +%.2fm) y retracción posterior hasta Y=%.2fm" % [
		lift_delta, rod_ext_y - rod_base_y, retracted_y
	])
	print("- Por qué pasó: Generic6DOFJoint3D lineal con motor en Y empujó contra el suelo usando stroke_m=0.60m")
	print("================================================================================")
	world.queue_free()

func _test_articulated_piston_joints() -> void:
	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(139, Vector3i(0, 0, 0), PartEnums.PartDirection.DOWN, 0)))
	graph.set_part_setting(Vector3i(0, 0, 0), "base_joint", "hinge")
	graph.set_part_setting(Vector3i(0, 0, 0), "base_axis", "Z")
	graph.set_part_setting(Vector3i(0, 0, 0), "base_angle", 40.0)
	graph.set_part_setting(Vector3i(0, 0, 0), "tip_joint", "conetwist")
	graph.set_part_setting(Vector3i(0, 0, 0), "tip_angle", 20.0)

	var spawner := VehicleSpawner.new()
	root.add_child(spawner)
	assert(spawner.spawn_from_graph(graph, Vector3(0.0, 2.0, 0.0)))
	var base_j := spawner.vehicle_root.get_node_or_null("PistonBaseJoint_0") as HingeJoint3D
	var tip_j := spawner.vehicle_root.get_node_or_null("PistonTipJoint_0") as ConeTwistJoint3D
	assert(base_j != null, "Debe instanciar HingeJoint3D en la base del pistón")
	assert(tip_j != null, "Debe instanciar ConeTwistJoint3D en la punta del pistón")
	assert(is_equal_approx(base_j.get_param(HingeJoint3D.PARAM_LIMIT_UPPER), deg_to_rad(40.0)))
	assert(is_equal_approx(tip_j.get_param(ConeTwistJoint3D.PARAM_SWING_SPAN), deg_to_rad(20.0)))
	spawner.queue_free()
	print("   ✅ Pistón articulado verificado: HingeJoint3D base (Z, ±40°) + ConeTwistJoint3D punta (±20°)")
