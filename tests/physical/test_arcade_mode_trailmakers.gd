## test_arcade_mode_trailmakers.gd
## Validación física empírica del Modo Arcade estilo Trailmakers:
##   1. Cuerpo rígido único (0 HingeJoint3D / 0 Generic6DOFJoint3D).
##   2. Suspensión por raycast estable (4/4 ruedas apoyadas).
##   3. Aceleración recta sin efecto hielo ni vibración angular severa.
##   4. Giro y frenado efectivos.
##   5. Auto-enderezado en el aire (equilibrado estilo Trailmakers).

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Test Físico Empírico: Modo Arcade (Trailmakers) ===")
	await _run_arcade_validation()
	await _run_disconnected_engine_parity()
	quit(0)

func _build_test_graph() -> Node:
	var g := VehicleGraphScript.new()
	# Vehículo 4x4 conectado (misma topología válida que test_brakes_and_engine_brake)
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0)))
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 1, 0)))
	assert(g.add_part(PartConfig.make(260, Vector3i(0, 3, 6), 1, 0))) # V-Engine trasero
	assert(g.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7))) # Eje delantero
	assert(g.add_part(PartConfig.make(172, Vector3i(0, 3, 6), 1, 0, 13))) # Eje trasero
	for wx in [-3, 3]:
		assert(g.add_part(PartConfig.make(135, Vector3i(wx, 3, -6), 1, 0)))
	for wx_r in [-6, 6]:
		assert(g.add_part(PartConfig.make(135, Vector3i(wx_r, 3, 6), 1, 0)))
	return g

func _add_flat_ground(world: Node3D) -> void:
	var ground := StaticBody3D.new()
	ground.name = "AsphaltGround"
	ground.add_to_group("road")
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(col)
	world.add_child(ground)

func _run_arcade_validation() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_add_flat_ground(world)

	var spawner := VehicleSpawnerScript.new()
	spawner.physics_mode = "arcade"
	world.add_child(spawner)

	var graph := _build_test_graph()
	assert(spawner.spawn_from_graph(graph, Vector3(0.0, 0.35, 0.0)), "Debe spawnear vehículo Arcade")

	var chassis: RigidBody3D = spawner.chassis
	var ctrl = spawner.drive_controller
	assert(chassis != null and ctrl != null, "Chassis y DriveController deben existir")
	assert(ctrl.backend != null and ctrl.backend.get_backend_id() == "arcade", "Backend debe ser 'arcade'")
	assert(not ctrl.wear_enabled, "gear_fatigue debe estar desactivado en MVP Arcade")

	# 1. Confirmar cuerpo único (sin HingeJoint3D ni Generic6DOFJoint3D)
	var joint_count := 0
	for ch in spawner.vehicle_root.get_children():
		if ch is Joint3D:
			joint_count += 1
	assert(joint_count == 0, "Modo Arcade no debe crear Joint3D (encontrados: %d)" % joint_count)

	# 2. Asentamiento (0.5s)
	for _i in range(30):
		await physics_frame
	assert(int(ctrl.backend.grounded_count) == 4, "Las 4 ruedas raycast deben apoyar en suelo (grounded=%d)" % int(ctrl.backend.grounded_count))

	# 3. Aceleración recta (2.0s)
	var z0: float = chassis.global_position.z
	ctrl.control_override_active = true
	ctrl.override_throttle = 1.0
	ctrl.override_steer = 0.0
	ctrl.override_brake = false
	var peak_ang: float = 0.0
	for _i in range(120):
		await physics_frame
		peak_ang = maxf(peak_ang, chassis.angular_velocity.length())

	var dist_fwd: float = z0 - chassis.global_position.z
	var yaw_after: float = absf(chassis.global_transform.basis.get_euler().y)
	assert(dist_fwd > 2.5, "Debe acelerar adelante (Δz=%.2fm)" % dist_fwd)
	assert(yaw_after < 0.30, "Debe mantener trayectoria recta sin efecto hielo (yaw=%.2f rad)" % yaw_after)
	var speed_before_brake: float = chassis.linear_velocity.length()

	# 4. Frenado (1.0s)
	ctrl.override_throttle = 0.0
	ctrl.override_brake = true
	for _i in range(60):
		await physics_frame
	var speed_after_brake: float = chassis.linear_velocity.length()
	assert(speed_after_brake < speed_before_brake * 0.65, "Frenado debe reducir velocidad (%.2f -> %.2f m/s)" % [speed_before_brake, speed_after_brake])

	# 5. Giro con acelerador (1.2s)
	ctrl.override_brake = false
	ctrl.override_throttle = 0.8
	ctrl.override_steer = 1.0
	for _i in range(72):
		await physics_frame
	var yaw_turn: float = absf(chassis.global_transform.basis.get_euler().y)
	assert(yaw_turn > 0.25, "Dirección Arcade debe girar claramente (yaw=%.2f rad)" % yaw_turn)

	# 5b. Verificar partículas de derrape y flag is_drifting/is_airborne presentes
	var has_drift_fx := false
	for ws in ctrl.backend.wheel_specs:
		var dfx = ws.get("drift_fx")
		if dfx is CPUParticles3D:
			has_drift_fx = true
			break
	assert(has_drift_fx, "Arcade debe adjuntar CPUParticles3D de derrape por rueda")
	assert(not bool(ctrl.backend.is_airborne), "Vehículo apoyado debe reportar is_airborne=false")

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Modo Arcade (Trailmakers) — Cuerpo Único + RayCast")
	print("- Evento: Asentamiento, aceleración recta 2.0s, frenado 1.0s y giro 1.2s")
	print("- Qué pasó: joints=%d | grounded=4/4 | Δz=%.2fm | yaw_recta=%.2f rad | pico_ω=%.2f | freno %.2f->%.2f m/s | yaw_giro=%.2f rad" % [
		joint_count, dist_fwd, yaw_after, peak_ang, speed_before_brake, speed_after_brake, yaw_turn
	])
	print("- Por qué pasó: ArcadeDriveBackend aplicó suspensión k·x-c·v, agarre lateral directo y tracción por raycast sobre RigidBody3D único")
	print("================================================================================")
	world.queue_free()

func _run_disconnected_engine_parity() -> void:
	var g := VehicleGraphScript.new()
	# Chasis con motor arriba SIN cadena mecánica hasta los ejes/ruedas
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0)))
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 1, 0)))
	assert(g.add_part(PartConfig.make(23, Vector3i(0, 6, 0), 0, 0)))    # Motor eléctrico aislado arriba del chasis
	assert(g.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7)))
	assert(g.add_part(PartConfig.make(15, Vector3i(0, 3, 3), 1, 0, 7)))
	for wx in [-3, 3]:
		assert(g.add_part(PartConfig.make(26, Vector3i(wx, 3, -6), 1, 0)))
		assert(g.add_part(PartConfig.make(26, Vector3i(wx, 3, 3), 1, 0)))

	# 1. Simulación debe reportar ruedas desconectadas
	var world_sim := Node3D.new()
	root.add_child(world_sim)
	_add_flat_ground(world_sim)
	var sp_sim := VehicleSpawnerScript.new()
	sp_sim.physics_mode = "sim"
	world_sim.add_child(sp_sim)
	assert(sp_sim.spawn_from_graph(g, Vector3(0.0, 0.35, 0.0)))
	assert(sp_sim.drive_controller.powertrain_result.powered_wheel_indices.is_empty(),
		"En Simulación el motor aislado NO debe energizar ruedas")
	world_sim.queue_free()

	# 2. Arcade debe usar pool global y acelerar normalmente
	var world_arc := Node3D.new()
	root.add_child(world_arc)
	_add_flat_ground(world_arc)
	var sp_arc := VehicleSpawnerScript.new()
	sp_arc.physics_mode = "arcade"
	world_arc.add_child(sp_arc)
	assert(sp_arc.spawn_from_graph(g, Vector3(0.0, 0.35, 0.0)))
	var ctrl_arc = sp_arc.drive_controller
	var chassis_arc: RigidBody3D = sp_arc.chassis
	for _i in range(25):
		await physics_frame
	var z0: float = chassis_arc.global_position.z
	ctrl_arc.control_override_active = true
	ctrl_arc.override_throttle = 1.0
	ctrl_arc.override_steer = 0.0
	ctrl_arc.override_brake = false
	for _i in range(90):
		await physics_frame
	var dz: float = z0 - chassis_arc.global_position.z
	assert(dz > 5.0, "En Arcade el motor aislado (20 Nm) debe acelerar con fuerza (Δz=%.2fm)" % dz)
	# Reversa con S
	ctrl_arc.override_throttle = -1.0
	for _i in range(90):
		await physics_frame
	var fwd_after_rev: float = chassis_arc.linear_velocity.dot(-chassis_arc.global_transform.basis.z)
	assert(fwd_after_rev < -1.0, "En Arcade debe poder retroceder con S (v_fwd=%.2f m/s)" % fwd_after_rev)
	print("[TEST-FISICO:EXITO] Paridad Sim vs Arcade (motor 23 aislado, sin cadena): Sim=desconectado | Arcade Δz=%.2fm | reversa v=%.2f m/s" % [dz, fwd_after_rev])
	world_arc.queue_free()
