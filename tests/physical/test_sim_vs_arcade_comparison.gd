## test_sim_vs_arcade_comparison.gd
## Validación comparativa Fase A3: Simulación vs Arcade sobre el mismo plano 4x4.
##   1. Persistencia UserPreferences (sim <-> arcade en archivo temporal).
##   2. Barrido de velocidad (20 / 40 / 60 / 83 m/s): sin penetración ni fuga lateral.
##   3. Superficie barro (surface_type="mud"): comparación de avance y estabilidad.
##   4. Rampa y salto en Arcade: detección de aire (is_airborne) y aterrizaje estable.

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")
const UserPreferences = preload("res://core/user_preferences.gd")

const TEST_PREFS_PATH := "user://test_settings_a3.cfg"

func _init() -> void:
	print("\n=== RSD Fase A3: Comparativa Simulación vs Arcade ===")
	_test_preferences_persistence()
	for spd in [20.0, 40.0, 60.0, 83.0]:
		var sim_res := await _run_velocity_case("sim", spd)
		var arc_res := await _run_velocity_case("arcade", spd)
		print("  v0=%4.0f m/s | SIM: min_y=%+.2f max_x=%.2f v_end=%5.1f | ARCADE: min_y=%+.2f max_x=%.2f v_end=%5.1f" % [
			spd, sim_res["min_y"], sim_res["max_x"], sim_res["v_end"],
			arc_res["min_y"], arc_res["max_x"], arc_res["v_end"],
		])
		assert(arc_res["min_y"] >= -0.10, "Arcade no debe atravesar suelo a %.0f m/s (min_y=%.2f)" % [spd, arc_res["min_y"]])
		assert(arc_res["max_x"] < 8.0, "Arcade no debe fugarse lateralmente a %.0f m/s (max_x=%.2f)" % [spd, arc_res["max_x"]])

	var sim_mud := await _run_mud_case("sim")
	var arc_mud := await _run_mud_case("arcade")
	print("  BARRO (μ=0.35) | SIM: Δz=%.2fm |ARCADE: Δz=%.2fm yaw=%.2f rad" % [sim_mud["dz"], arc_mud["dz"], arc_mud["yaw"]])
	assert(arc_mud["dz"] > 1.0, "Arcade debe avanzar sobre barro (Δz=%.2fm)" % arc_mud["dz"])
	assert(arc_mud["yaw"] < 0.35, "Arcade debe mantener trayectoria estable en barro (yaw=%.2f)" % arc_mud["yaw"])

	var ramp_res := await _run_arcade_ramp_case()
	print("  RAMPA ARCADE   | aire_detectado=%s | max_y=%.2fm | final_up_y=%.2f" % [
		str(ramp_res["saw_air"]), ramp_res["max_y"], ramp_res["final_up_y"]
	])
	assert(ramp_res["saw_air"], "Arcade debe detectar estado aéreo en rampa")
	assert(ramp_res["final_up_y"] > 0.75, "Arcade debe aterrizar enderezado (up.y=%.2f)" % ramp_res["final_up_y"])

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Comparativa Fase A3: Simulación vs Arcade")
	print("- Qué pasó: Persistencia OK, barrido 20-83 m/s estable, barro y rampa verificados")
	print("================================================================================")
	quit(0)

func _test_preferences_persistence() -> void:
	UserPreferences.save_physics_mode("arcade", TEST_PREFS_PATH)
	assert(UserPreferences.load_physics_mode(TEST_PREFS_PATH) == "arcade", "Debe persistir 'arcade'")
	UserPreferences.save_physics_mode("sim", TEST_PREFS_PATH)
	assert(UserPreferences.load_physics_mode(TEST_PREFS_PATH) == "sim", "Debe persistir 'sim'")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PREFS_PATH))
	print("  ✅ Persistencia UserPreferences verificada (sim <-> arcade)")

func _build_graph() -> Node:
	var g := VehicleGraphScript.new()
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0)))
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0)))
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)))
	assert(g.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 0, 0)))
	assert(g.add_part(PartConfig.make(260, Vector3i(0, 3, 6), 1, 0)))
	assert(g.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7)))
	assert(g.add_part(PartConfig.make(172, Vector3i(0, 3, 6), 1, 0, 13)))
	for wx in [-3, 3]:
		assert(g.add_part(PartConfig.make(135, Vector3i(wx, 3, -6), 1, 0)))
	for wx_r in [-6, 6]:
		assert(g.add_part(PartConfig.make(135, Vector3i(wx_r, 3, 6), 1, 0)))
	return g

func _add_ground(world: Node3D, surface_type: String = "asphalt") -> void:
	var ground := StaticBody3D.new()
	ground.add_to_group("road")
	ground.set_meta("surface_type", surface_type)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 600.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, -200.0)
	ground.add_child(col)
	world.add_child(ground)

func _run_velocity_case(mode: String, v0: float) -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	_add_ground(world, "asphalt")
	var sp := VehicleSpawnerScript.new()
	sp.physics_mode = mode
	world.add_child(sp)
	sp.spawn_from_graph(_build_graph(), Vector3(0.0, 0.35, 0.0))
	var ch: RigidBody3D = sp.chassis
	var ctrl = sp.drive_controller
	ctrl.control_override_active = true
	ctrl.override_throttle = 0.0
	ctrl.override_steer = 0.0
	ctrl.override_brake = false
	for _i in range(15):
		await physics_frame
	ch.linear_velocity = Vector3(0.0, 0.0, -v0)
	var min_y := 999.0
	var max_x := 0.0
	for _i in range(90):
		await physics_frame
		min_y = minf(min_y, ch.global_position.y)
		max_x = maxf(max_x, absf(ch.global_position.x))
	var v_end := ch.linear_velocity.length()
	world.queue_free()
	await process_frame
	return { "min_y": min_y, "max_x": max_x, "v_end": v_end }

func _run_mud_case(mode: String) -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	_add_ground(world, "mud")
	var sp := VehicleSpawnerScript.new()
	sp.physics_mode = mode
	world.add_child(sp)
	sp.spawn_from_graph(_build_graph(), Vector3(0.0, 0.35, 0.0))
	var ch: RigidBody3D = sp.chassis
	var ctrl = sp.drive_controller
	for _i in range(20):
		await physics_frame
	var z0 := ch.global_position.z
	ctrl.control_override_active = true
	ctrl.override_throttle = 1.0
	ctrl.override_steer = 0.0
	ctrl.override_brake = false
	for _i in range(90):
		await physics_frame
	var dz := z0 - ch.global_position.z
	var yaw := absf(ch.global_transform.basis.get_euler().y)
	world.queue_free()
	await process_frame
	return { "dz": dz, "yaw": yaw }

func _run_arcade_ramp_case() -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	_add_ground(world, "asphalt")
	var ramp := StaticBody3D.new()
	ramp.add_to_group("road")
	var rcol := CollisionShape3D.new()
	var rbox := BoxShape3D.new()
	rbox.size = Vector3(12.0, 0.5, 10.0)
	rcol.shape = rbox
	ramp.add_child(rcol)
	ramp.position = Vector3(0.0, 0.65, -16.0)
	ramp.rotation_degrees = Vector3(18.0, 0.0, 0.0)
	world.add_child(ramp)

	var sp := VehicleSpawnerScript.new()
	sp.physics_mode = "arcade"
	world.add_child(sp)
	sp.spawn_from_graph(_build_graph(), Vector3(0.0, 0.35, 0.0))
	var ch: RigidBody3D = sp.chassis
	var ctrl = sp.drive_controller
	ctrl.control_override_active = true
	ctrl.override_throttle = 1.0
	ctrl.override_steer = 0.0
	ctrl.override_brake = false
	var saw_air := false
	var max_y := 0.0
	for _i in range(240):
		await physics_frame
		max_y = maxf(max_y, ch.global_position.y)
		if bool(ctrl.backend.is_airborne):
			saw_air = true
	var final_up_y := ch.global_transform.basis.y.normalized().y
	world.queue_free()
	await process_frame
	return { "saw_air": saw_air, "max_y": max_y, "final_up_y": final_up_y }
