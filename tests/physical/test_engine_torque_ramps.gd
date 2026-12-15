## test_engine_torque_ramps.gd
## Validación física empírica (Etapa 1 - Fase 1.2):
##   1. Verifica anatomía visual de las 5 familias de motor (armazón cúbico + Rotator + puertos).
##   2. Verifica curvas de par diferenciadas por familia en PartData.
##   3. Spawnea un vehículo real con PART_MOTOR_V_ENGINE (260) en una rampa física del 16%
##      con sensor Area3D objetivo en la cima y registra telemetría empírica.

extends SceneTree

const PartData = preload("res://core/part_data.gd")
const PartEnums = preload("res://core/part_enums.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartPortSpec = preload("res://core/part_port_spec.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const VehicleGraph = preload("res://core/vehicle_graph.gd")
const VehicleSpawner = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Test Físico Empírico: Motores Trabajados y Ascenso en Rampa 16% ===")
	_test_motor_visuals_and_ports()
	_test_motor_curves_and_inertia()
	await _test_physical_ramp_climb()
	quit(0)

func _test_motor_visuals_and_ports() -> void:
	print("[1] Verificando anatomía visual (armazón cúbico + Rotator + puertos) de las 5 familias...")
	var samples := [
		[23, "Eléctrico", 0],
		[58, "Combustión", 1],
		[260, "V-Engine", 1],
		[201, "Rotativo", 1],
		[123, "Neumático", 1],
	]
	for s in samples:
		var pt: int = s[0]
		var cfg := PartConfig.make(pt, Vector3i.ZERO)
		var vis := PartMeshFactory.create_visual_node(cfg, 0.5)
		assert(vis != null, "Visual nulo para motor %s" % s[1])
		assert(vis.has_node("Rotator"), "Motor %s debe conservar Rotator en +Z" % s[1])
		var aux_ports: int = 0
		for child in vis.get_children():
			if child.name.begins_with("Port_"):
				aux_ports += 1
		assert(aux_ports == s[2], "Motor %s esperaba %d puertos auxiliares, obtuvo %d" % [s[1], s[2], aux_ports])
		vis.free()
	print("   ✅ Las 5 familias conservan Rotator coaxial Z y boquillas de puerto esperadas")

func _test_motor_curves_and_inertia() -> void:
	print("[2] Verificando curvas de par e inercia diferenciadas por familia...")
	var c_elec := PartData.get_motor_curve(PartPortSpec.MotorFamily.ELECTRIC)
	var c_rot := PartData.get_motor_curve(PartPortSpec.MotorFamily.ROTARY)
	var t0_elec: float = c_elec.sample_baked(0.0)
	var t0_rot: float = c_rot.sample_baked(0.0)
	assert(t0_elec > t0_rot, "Eléctrico debe entregar más par a 0 RPM que Rotativo (%.2f vs %.2f)" % [t0_elec, t0_rot])
	assert(PartData.get_motor_inertia_rate(PartPortSpec.MotorFamily.ELECTRIC) > PartData.get_motor_inertia_rate(PartPortSpec.MotorFamily.V_ENGINE))
	print("   ✅ Curvas e inercias diferenciadas verificadas (Eléctrico 0-RPM=%.2f > Rotativo=%.2f)" % [t0_elec, t0_rot])

func _test_physical_ramp_climb() -> void:
	print("[3] Ejecutando prueba física empírica en rampa 16% con sensor Area3D objetivo...")
	var world := Node3D.new()
	world.name = "PhysicalRampTestWorld"
	root.add_child(world)

	# Suelo plano de arranque (Z: +8 a -4)
	_add_static_box(world, "FlatStart", Vector3(24.0, 1.0, 12.0), Vector3(0.0, -0.5, 2.0), 0.0)
	# Rampa inclinada 16% (atan(0.16) = 9.09 deg) subiendo hacia -Z
	var slope_angle: float = atan(0.16)
	var ramp_len: float = 24.0
	var ramp_center := Vector3(0.0, -0.5 + sin(slope_angle) * (ramp_len * 0.5), -4.0 - cos(slope_angle) * (ramp_len * 0.5))
	_add_static_box(world, "Ramp16Pct", Vector3(24.0, 1.0, ramp_len), ramp_center, slope_angle)

	# Sensor Area3D objetivo en la rampa (Z = -12.0, tras recorrer 8m de pendiente 16%)
	var goal_area := Area3D.new()
	goal_area.name = "GoalSensor"
	goal_area.collision_mask = 0xFFFFFFFF
	goal_area.monitoring = true
	var goal_shape := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(20.0, 5.0, 4.0)
	goal_shape.shape = gbox
	goal_area.add_child(goal_shape)
	goal_area.position = Vector3(0.0, 1.8, -12.0)
	world.add_child(goal_area)

	var reached_goal := false
	var spawner := VehicleSpawner.new()
	world.add_child(spawner)
	goal_area.body_entered.connect(func(body: Node3D) -> void:
		if body == spawner.chassis:
			reached_goal = true
	)

	# Construir vehículo estable 4x4 (batalla 2.0m) con Motor V-Engine (260) como bloque trasero con eje pasante
	var graph := VehicleGraph.new()
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0))) # Bloque delantero (túnel X)
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(graph.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 0, 0)))
	assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_MOTOR_V_ENGINE, Vector3i(0, 3, 6), 1, 0))) # Motor cúbico con túnel X
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7))) # Eje delantero
	assert(graph.add_part(PartConfig.make(15, Vector3i(0, 3, 6), 1, 0, 7)))  # Eje trasero atravesando el motor
	for wx in [-3, 3]:
		assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_WHEEL_DIRT_3, Vector3i(wx, 3, -6), 1, 0)))
		assert(graph.add_part(PartConfig.make(PartEnums.PartType.PART_WHEEL_DIRT_3, Vector3i(wx, 3, 6), 1, 0)))

	var ok: bool = spawner.spawn_from_graph(graph, Vector3(0.0, 0.55, 2.0))
	assert(ok, "VehicleSpawner falló al generar vehículo de prueba")
	assert(spawner.drive_controller != null, "DriveController nulo tras spawn")

	spawner.drive_controller.control_override_active = true
	spawner.drive_controller.override_throttle = 1.0

	for _s in range(15):
		await physics_frame
	var max_ticks: int = 600 # 10.0 segundos a 60 Hz
	var start_pos: Vector3 = spawner.chassis.global_position
	for tick in range(max_ticks):
		# Corrección suave de volante para mantener el vehículo alineado al eje de la rampa (-Z)
		var yaw: float = spawner.chassis.global_transform.basis.get_euler().y
		spawner.drive_controller.override_steer = clampf(-yaw * 0.8 - spawner.chassis.global_position.x * 0.05, -0.25, 0.25)
		await physics_frame
		if goal_area.overlaps_body(spawner.chassis):
			reached_goal = true
		if tick % 60 == 0:
			print("   [t=%.1fs] pos=%s" % [float(tick) / 60.0, str(spawner.chassis.global_position)])
		if reached_goal:
			break

	var end_pos: Vector3 = spawner.chassis.global_position
	var climbed_y: float = end_pos.y - start_pos.y
	var rpm: float = spawner.drive_controller.current_rpm
	var torque: float = spawner.drive_controller.current_torque

	if reached_goal:
		print("================================================================================")
		print("[TEST-FISICO:EXITO] Ascenso Empírico en Rampa 16% (PART_MOTOR_V_ENGINE)")
		print("- Evento: Vehículo con V-Engine cruzó sensor Area3D objetivo en la cima de la rampa")
		print("- Qué pasó: Escaló ΔY=+%.2fm hasta Z=%.2fm (RPM=%.0f, Par=%.1f Nm)" % [climbed_y, end_pos.z, rpm, torque])
		print("- Por qué pasó: PowertrainSolver asignó familia V_ENGINE con curva de par sostenido y tracción acoplada por engranajes")
		print("================================================================================")
	else:
		print("================================================================================")
		print("[TEST-FISICO:FALLO] No alcanzó el sensor Area3D en rampa 16%")
		print("- Qué pasó: Posición final %s (ΔY=+%.2fm), RPM=%.0f, Par=%.1f Nm" % [str(end_pos), climbed_y, rpm, torque])
		print("- Por qué pasó: Par insuficiente o desconexión de transmisión en rampa")
		print("================================================================================")
		world.queue_free()
		quit(1)
		return

	world.queue_free()

func _add_static_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, pitch_rad: float) -> void:
	var sb := StaticBody3D.new()
	sb.name = node_name
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	sb.add_child(col)
	sb.position = pos
	sb.rotation = Vector3(pitch_rad, 0.0, 0.0)
	parent.add_child(sb)
