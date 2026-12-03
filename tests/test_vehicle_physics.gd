extends SceneTree

func _init() -> void:
	print("\n=== RSD Vehicle Physics, Multi-Island & Curves Test ===")

	var graph_script = load("res://core/vehicle_graph.gd")
	var graph = graph_script.new()

	# 1. Vehículo Principal (10 piezas contiguas con ejes pasantes y ruedas montadas)
	var c1 := PartConfig.make(9, Vector3i(0, 3, 0), 0, 0)
	var c2 := PartConfig.make(9, Vector3i(0, 3, -3), 1, 0) # Túnel orientado en X para eje delantero
	var c3 := PartConfig.make(9, Vector3i(0, 3, 3), 1, 0)  # Túnel orientado en X para eje trasero
	var motor := PartConfig.make(23, Vector3i(0, 6, 0), 0, 0)

	var axle_f := PartConfig.make(15, Vector3i(0, 3, -3), 1, 0, 7)
	var axle_r := PartConfig.make(15, Vector3i(0, 3, 3), 1, 0, 7)

	var w_fl := PartConfig.make(26, Vector3i(-3, 3, -3), 1, 0)
	var w_fr := PartConfig.make(26, Vector3i(3, 3, -3), 1, 0)
	var w_rl := PartConfig.make(26, Vector3i(-3, 3, 3), 1, 0)
	var w_rr := PartConfig.make(26, Vector3i(3, 3, 3), 1, 0)

	assert(graph.add_part(c1))
	assert(graph.add_part(c2))
	assert(graph.add_part(c3))
	assert(graph.add_part(motor))
	assert(graph.add_part(axle_f))
	assert(graph.add_part(axle_r))
	assert(graph.add_part(w_fl))
	assert(graph.add_part(w_fr))
	assert(graph.add_part(w_rl))
	assert(graph.add_part(w_rr))

	# 2. Isla Secundaria (remolque a distancia: viga + eje + rueda = 3 piezas)
	var sec_block := PartConfig.make(9, Vector3i(24, 3, 0), 1, 0) # Túnel orientado en X
	var sec_axle := PartConfig.make(15, Vector3i(24, 3, 0), 1, 0, 7)
	var sec_wheel := PartConfig.make(26, Vector3i(27, 3, 0), 1, 0)
	assert(graph.add_part(sec_block))
	assert(graph.add_part(sec_axle))
	assert(graph.add_part(sec_wheel))

	print("   Grafo creado: %d piezas en total" % graph.part_count())
	assert(graph.part_count() == 13, "Grafo debería tener 13 piezas")

	var islands: Array = graph.get_connected_components()
	print("   Islas detectadas por get_connected_components(): %d" % islands.size())
	assert(islands.size() == 2, "Debería haber 2 componentes/islas separadas")
	assert(islands[0].size() == 10, "La isla principal debe tener 10 piezas")
	assert(islands[1].size() == 3, "La isla secundaria debe tener 3 piezas")

	# Probar Spawner
	var spawner_script = load("res://driving/vehicle_spawner.gd")
	var spawner: VehicleSpawner = spawner_script.new()
	root.add_child(spawner)

	var ok: bool = spawner.spawn_from_graph(graph, Vector3(0, 0, 0))
	assert(ok, "spawn_from_graph falló")
	assert(spawner.chassis != null, "Chassis principal no fue creado")
	assert(spawner.vehicle_root != null, "VehicleRoot no fue creado")

	# Verificar nodos creados en VehicleRoot
	var vroot: Node3D = spawner.vehicle_root
	var child_count := vroot.get_child_count()
	print("   VehicleRoot tiene %d nodos hijos" % child_count)

	# Verificar isla secundaria como cuerpo físico independiente y posición correcta
	var sec_body := vroot.get_node_or_null("Island_1") as RigidBody3D
	assert(sec_body != null, "Island_1 no fue generado como cuerpo RigidBody3D independiente")
	assert(spawner.chassis.get_collision_exceptions().has(sec_body), "Chassis debe tener excepción de colisión con Island_1")
	assert(sec_body.get_collision_exceptions().has(spawner.chassis), "Island_1 debe tener excepción de colisión con Chassis")
	assert(absf(sec_body.position.x - spawner.chassis.position.x) > 3.0, "Island_1 debe respetar su posición en X (4.0m de distancia), no colapsar en el chasis")
	print("   ✅ Isla secundaria generada exitosamente con posición relativa y excepciones de colisión")

	# Verificar controlador, curvas y parámetros de dirección
	var ctrl := vroot.get_node_or_null("DriveController") as DriveController
	assert(ctrl != null, "DriveController no encontrado")
	assert(ctrl.has_engine, "Debería detectar motor")
	assert(ctrl.has_wheels, "Debería detectar ruedas")
	assert(ctrl.steer_joints.size() == 2, "Debería tener 2 joints de dirección delanteros")
	assert(ctrl.traction_joints.size() == 4, "Debería tener 4 joints de tracción")

	# Verificar curvas de motor y tracción
	assert(ctrl.motor_curve != null, "Curva de motor no inicializada")
	assert(ctrl.traction_curve != null, "Curva de tracción no inicializada")
	var mid_torque_factor: float = ctrl.motor_curve.sample_baked(0.55)
	assert(mid_torque_factor >= 0.95, "El par a medio régimen debe ser el pico (~1.0)")
	print("   ✅ Curva de potencia del motor activa (pico a 55%% RPM: %.2f)" % mid_torque_factor)

	var optimal_grip: float = ctrl.traction_curve.sample_baked(0.25)
	var slip_grip: float = ctrl.traction_curve.sample_baked(1.0)
	assert(optimal_grip > slip_grip, "El agarre óptimo debe ser mayor que el agarre en derrape")
	print("   ✅ Curva de tracción activa (óptimo: %.2f vs derrape: %.2f, torque máx: %.1f Nm)" % [optimal_grip, slip_grip, ctrl.max_wheel_torque])

	# Verificar auto-centrado y fuerza de dirección (vehicle_controller_v1.gd)
	assert(ctrl.return_speed >= 5.0, "return_speed debe ser adecuado para auto-centrado activo")
	assert(ctrl.steer_force >= 1000.0, "steer_force debe ser sólido para evitar holgura")
	print("   ✅ Auto-centrado y rigidez de dirección verificados (return_speed: %.1f, steer_force: %.1f)" % [ctrl.return_speed, ctrl.steer_force])

	# En este vehículo no hay ejes conectando el motor a las ruedas: DEBE ESTAR DESCONECTADO
	assert(ctrl.gear_ratio_display.contains("sin tracción"), "Vehículo sin ejes debe reportar sin tracción")
	print("   ✅ Ruedas desconectadas detectadas: %s" % ctrl.gear_ratio_display)

	spawner.despawn()
	assert(spawner.vehicle_root == null, "despawn falló en limpiar vehicle_root")
	print("   ✅ Despawn limpio de todos los cuerpos e islas")

	# 3. Probar Vehículo con Caja de Engranajes Mecánica y Conexión (Gear 8 -> Gear 24 a distancia 6)
	print("\n   Probando vehículo con transmisión de engranajes reductora...")
	var gear_graph = graph_script.new()
	# Bastidor del chasis en X=3 y X=6
	gear_graph.add_part(PartConfig.make(9,  Vector3i(3, 3, 0),  0, 0))
	gear_graph.add_part(PartConfig.make(9,  Vector3i(6, 3, 0),  0, 0))

	# Motor en (0,3,0), Gear 8 en (0,3,3), Gear 24 en (6,3,3) a distancia 6 micro-voxeles en X
	# Eje continuo en (6,3,3) conectando a rueda en (6,3,6)
	var g_mot := PartConfig.make(23, Vector3i(0, 3, 0), 0, 0)
	var g_g8  := PartConfig.make(21, Vector3i(0, 3, 3), 0, 0)
	var g_g24 := PartConfig.make(22, Vector3i(6, 3, 3), 0, 0)
	var g_ax  := PartConfig.make(15, Vector3i(6, 3, 3), 0, 0, 7)
	var g_w1  := PartConfig.make(26, Vector3i(6, 3, 6), 0, 0)

	assert(gear_graph.add_part(g_mot))
	assert(gear_graph.add_part(g_g8))
	assert(gear_graph.add_part(g_g24))
	assert(gear_graph.add_part(g_ax))
	assert(gear_graph.add_part(g_w1))

	var ok_geared: bool = spawner.spawn_from_graph(gear_graph, Vector3(0, 0, 0))
	assert(ok_geared, "spawn_from_graph falló con engranajes")
	var g_vroot: Node3D = spawner.vehicle_root
	var g_ctrl := g_vroot.get_node_or_null("DriveController") as DriveController
	assert(g_ctrl != null, "DriveController con engranajes no encontrado")
	assert(g_ctrl.powertrain_result != null, "PowertrainResult no debe ser nulo")
	assert(g_ctrl.powertrain_result.has_gearbox, "Debe detectar caja de engranajes")
	assert(is_equal_approx(g_ctrl.powertrain_result.total_ratio, 3.0), "Ratio debe ser 3.0 (24/8)")
	assert(g_ctrl.gear_rotators.size() >= 2, "Debe haber rotadores de engranajes activos para animación")
	print("   ✅ Transmisión con engranajes activa: %s" % g_ctrl.gear_ratio_display)
	print("   ✅ Rotadores para animación cinemática vinculados: %d piezas" % g_ctrl.gear_rotators.size())

	spawner.despawn()
	spawner.queue_free()
	graph.free()
	gear_graph.free()

	print("\n=== Todos los tests pasaron exitosamente ✅ ===")
	quit()
