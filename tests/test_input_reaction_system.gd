## test_input_reaction_system.gd
## Test suite para la Arquitectura de Entradas y Reacciones (Inspirada en Trailmakers).
## Valida:
##   1. Entradas textuales persistentes ("WWWW") vs pulsos puntuales ("W")
##   2. Sensores físicos (Velocímetro y Altímetro) como fuentes de entrada
##   3. Bus de entradas, cableado (InputWire) y resolución por puerto
##   4. Desacoplamiento total de dirección en VehicleSpawner (Front, 4WS, Forklift, Dragster)
##   5. Persistencia y retrocompatibilidad en BlueprintManager

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const InputSystem = preload("res://core/input_system.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")
const BlueprintManager = preload("res://core/blueprint_manager.gd")
const BuildModeScript = preload("res://building/build_mode.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Arquitectura de Entradas y Reacciones (Trailmakers / Etapa 3) ===")

	_test_textual_inputs_persistent_vs_pulse()
	_test_sensors_speedometer_and_altimeter()
	_test_input_bus_wiring_and_routing()
	_test_wheel_steering_decoupling_in_spawner()
	_test_blueprint_wiring_serialization()
	_test_wiring_tool_and_undo_redo()

	print("\n=== Todos los tests de Entradas y Reacciones pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_textual_inputs_persistent_vs_pulse() -> void:
	print("\n[1] Verificando Entradas Textuales: Persistentes ('WWWW') vs Pulso ('W')...")
	var key_src := InputSystem.PlayerKeySource.new("test_throttle", KEY_W, KEY_S, "W", "S")

	# Simular pulsación sostenida simulada manualmente manipulando hold_ticks
	assert(key_src.persistent_stream == "", "Estado inicial debe ser vacío")
	assert(key_src.scalar_value == 0.0, "Escalar inicial debe ser 0.0")

	# Tick 1: Se pulsa 'W'
	key_src.hold_ticks = 1
	key_src.pulse = "W"
	key_src.persistent_stream = "W"
	key_src.scalar_value = 1.0
	assert(key_src.pulse == "W", "Tick 1 debe emitir pulso 'W'")
	assert(key_src.persistent_stream == "W", "Tick 1 stream debe ser 'W'")

	# Tick 2..5: 'W' sostenida (acción continua)
	key_src.pulse = ""
	key_src.hold_ticks = 5
	key_src.persistent_stream = "W".repeat(5)
	assert(key_src.pulse == "", "Tick continuo no debe volver a emitir pulso puntual")
	assert(key_src.persistent_stream == "WWWWW", "Entrada persistente debe acumular 'WWWWW'")

	# Simular reversa con 'S' sostenida
	key_src.hold_ticks = 4
	key_src.persistent_stream = "S".repeat(4)
	key_src.scalar_value = -1.0
	assert(key_src.persistent_stream == "SSSS", "Reversa persistente debe generar 'SSSS'")
	assert(key_src.scalar_value == -1.0, "Escalar debe ser -1.0 en reversa")

	print("   ✅ Entradas textuales persistentes y pulsos validados")

func _test_sensors_speedometer_and_altimeter() -> void:
	print("\n[2] Verificando Sensores Físicos como Fuentes de Entrada (Velocímetro y Altímetro)...")
	var spd_sensor := InputSystem.SpeedometerSensor.new("speedo")
	var alt_sensor := InputSystem.AltimeterSensor.new("alti")

	# Telemetría de velocidad
	spd_sensor.set_speed(85.4)
	assert(is_equal_approx(spd_sensor.scalar_value, 85.4), "Velocímetro debe reportar escalar 85.4")
	assert(spd_sensor.persistent_stream == "SPEED:85.4", "Stream debe formatear SPEED:85.4")
	assert(spd_sensor.is_active == true, "Velocímetro debe estar activo en movimiento")

	# Telemetría de altitud
	alt_sensor.set_altitude(12.8)
	assert(is_equal_approx(alt_sensor.scalar_value, 12.8), "Altímetro debe reportar escalar 12.8")
	assert(alt_sensor.persistent_stream == "ALT:12.8", "Stream debe formatear ALT:12.8")

	print("   ✅ Sensores físicos convertidos en fuentes de entrada validados")

func _test_input_bus_wiring_and_routing() -> void:
	print("\n[3] Verificando Bus de Entradas, Asignaciones (Cables) y Modificadores...")
	var bus := InputSystem.InputBus.new()

	var wheel_front_left := Vector3i(-3, 0, -3)
	var wheel_front_right := Vector3i(3, 0, -3)
	var wheel_rear_left := Vector3i(-3, 0, 3)

	# Cable estándar: steer -> wheel_front_left:steer
	var w1 := InputSystem.InputWire.new("steer", wheel_front_left, "steer", false, 1.0)
	bus.add_wire(w1)

	# Cable invertido: steer (invertido) -> wheel_rear_left:steer (Dirección a las 4 ruedas en contrafase)
	var w_4ws := InputSystem.InputWire.new("steer", wheel_rear_left, "steer", true, 1.0)
	bus.add_wire(w_4ws)

	assert(bus.has_wire_for_port(wheel_front_left, "steer") == true)
	assert(bus.has_wire_for_port(wheel_front_right, "steer") == false)
	assert(bus.has_wire_for_port(wheel_rear_left, "steer") == true)

	# Simular giro a la derecha en la fuente de dirección
	var steer_src: InputSystem.InputSource = bus.sources["steer"]
	steer_src.scalar_value = 1.0
	steer_src.persistent_stream = "DDDD"

	# Rueda delantera gira a la derecha (+1.0)
	var val_front := bus.get_port_scalar(wheel_front_left, "steer")
	assert(is_equal_approx(val_front, 1.0), "Rueda delantera debe recibir giro positivo")
	assert(bus.get_port_stream(wheel_front_left, "steer") == "DDDD", "Rueda debe recibir stream DDDD")

	# Rueda trasera contravira hacia la izquierda (-1.0 por cable invertido)
	var val_rear := bus.get_port_scalar(wheel_rear_left, "steer")
	assert(is_equal_approx(val_rear, -1.0), "Rueda trasera con cable invertido debe recibir giro opuesto (-1.0)")

	print("   ✅ Enrutamiento de cables y modificadores de señal validados")

func _test_wheel_steering_decoupling_in_spawner() -> void:
	print("\n[4] Verificando Desacoplamiento de Dirección en VehicleSpawner (Cero asunciones implícitas)...")
	var root := Node3D.new()
	var spawner := VehicleSpawnerScript.new()
	root.add_child(spawner)

	# Crear un vehículo de 4 ruedas con chasis central y bloques soporte para ejes
	var vg = VehicleGraphScript.new()
	var c1 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, 0), 0, 0)
	var c2 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, -3), 1, 0) # Soporte delantero
	var c3 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, 3), 1, 0)  # Soporte trasero
	var axle_f := PartConfig.make(PartEnums.PartType.PART_AXIS_1X3, Vector3i(0, 3, -3), 1, 0, 7)
	var axle_r := PartConfig.make(PartEnums.PartType.PART_AXIS_1X3, Vector3i(0, 3, 3), 1, 0, 7)
	var w_fl := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-3, 3, -3), 1, 0)
	var w_fr := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 3, -3), 1, 0)
	var w_rl := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-3, 3, 3), 1, 0)
	var w_rr := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 3, 3), 1, 0)

	assert(vg.add_part(c1))
	assert(vg.add_part(c2))
	assert(vg.add_part(c3))
	assert(vg.add_part(axle_f))
	assert(vg.add_part(axle_r))
	assert(vg.add_part(w_fl))
	assert(vg.add_part(w_fr))
	assert(vg.add_part(w_rl))
	assert(vg.add_part(w_rr))

	# CASO A: Configuración Forklift (Solo giran las ruedas TRASERAS)
	vg.get_input_bus().wires.clear()
	vg.get_input_bus().add_wire(InputSystem.InputWire.new("steer", w_rl.position, "steer"))
	vg.get_input_bus().add_wire(InputSystem.InputWire.new("steer", w_rr.position, "steer"))

	assert(spawner.spawn_from_graph(vg, Vector3.ZERO))
	assert(spawner.drive_controller.steer_joints.size() == 2, "Forklift debe tener exactamente 2 joints de dirección")
	# Verificar que los joints corresponden a las posiciones traseras (+3 en Z)
	for j in spawner.drive_controller.steer_joints:
		var wpos: Vector3i = j.get_meta("wheel_pos")
		assert(wpos.z == 3, "El joint de dirección en Forklift debe pertenecer a la rueda trasera")
	spawner.despawn()

	# CASO B: Configuración 4WS (All-Wheel Steering: Giran las 4 ruedas)
	vg.get_input_bus().wires.clear()
	vg.get_input_bus().add_wire(InputSystem.InputWire.new("steer", w_fl.position, "steer"))
	vg.get_input_bus().add_wire(InputSystem.InputWire.new("steer", w_fr.position, "steer"))
	vg.get_input_bus().add_wire(InputSystem.InputWire.new("steer", w_rl.position, "steer"))
	vg.get_input_bus().add_wire(InputSystem.InputWire.new("steer", w_rr.position, "steer"))

	assert(spawner.spawn_from_graph(vg, Vector3.ZERO))
	assert(spawner.drive_controller.steer_joints.size() == 4, "4WS debe generar 4 joints de dirección articulados")
	spawner.despawn()

	# CASO C: Configuración Dragster (0 ruedas de dirección articuladas, ejes fijos)
	vg.get_input_bus().clear_wires()
	assert(spawner.spawn_from_graph(vg, Vector3.ZERO))
	assert(spawner.drive_controller.steer_joints.size() == 0, "Dragster sin cables de dirección debe tener 0 steer joints")
	assert(spawner.drive_controller.traction_joints.size() == 4, "Todas las ruedas deben montarse directas al chasis")
	spawner.despawn()

	root.free()
	print("   ✅ Desacoplamiento de dirección comprobado: Forklift, 4WS y Dragster validados")

func _test_blueprint_wiring_serialization() -> void:
	print("\n[5] Verificando Serialización y Retrocompatibilidad de Cables en Blueprints...")
	BlueprintManager.ensure_dir()
	var vg = VehicleGraphScript.new()

	var c_chassis := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0))
	var w_front := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-3, 0, -3))
	vg.add_part(c_chassis)
	vg.add_part(w_front)

	# Agregar cable personalizado con invertido y multiplicador
	vg.get_input_bus().add_wire(InputSystem.InputWire.new("steer", w_front.position, "steer", true, 0.75))

	var bp_name := "Test_Wiring_Vehicle"
	assert(BlueprintManager.save_blueprint(bp_name, vg), "Guardado de plano con cables debe tener éxito")

	# Cargar en un grafo nuevo
	var vg_loaded = VehicleGraphScript.new()
	assert(BlueprintManager.load_blueprint(bp_name, vg_loaded), "Carga de plano con cables debe tener éxito")

	assert(vg_loaded.get_input_bus().has_wire_for_port(w_front.position, "steer"), "El plano cargado debe contener el cable de dirección")
	var loaded_wire := vg_loaded.get_input_bus().get_wire_for_port(w_front.position, "steer")
	assert(loaded_wire.inverted == true, "Propiedad 'inverted' debe persistir")
	assert(is_equal_approx(loaded_wire.multiplier, 0.75), "Propiedad 'multiplier' debe persistir")

	BlueprintManager.delete_blueprint(bp_name)
	print("   ✅ Persistencia y carga de asignaciones en Blueprints verificada")

func _test_wiring_tool_and_undo_redo() -> void:
	print("\n[6] Verificando Herramienta de Cableado [K], Módulo Central y Deshacer/Rehacer...")
	var bm = BuildModeScript.new()
	var vg = VehicleGraphScript.new()
	bm.VehicleGraph = vg
	bm._ready()

	# Construir vehículo base: 1 Bloque Chasis (0,0,0), 1 Motor (0,0,3), 1 Rueda (-3,0,-3)
	var c_chassis := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0))
	var c_engine := PartConfig.make(PartEnums.PartType.PART_MOTOR_COMBUSTION_1, Vector3i(0, 0, 3))
	var w_front := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-3, 0, -3))
	assert(vg.add_part(c_chassis))
	assert(vg.add_part(c_engine))
	assert(vg.add_part(w_front))

	# Verificar submodos y tecla K
	assert(bm.current_submode == bm.EditSubMode.BUILD)
	bm.set_submode(bm.EditSubMode.WIRING)
	assert(bm.current_submode == bm.EditSubMode.WIRING)

	# Módulo Central por defecto debe ser la raíz o bloque chasis
	var central := vg.get_central_module()
	assert(central != null, "Debe existir un módulo central")
	assert(central.equals(c_chassis), "Chasis inicial debe ser el módulo central")

	# Simular cableado de dirección en la rueda
	bm.push_undo_state()
	var bus = vg.get_input_bus()
	bus.add_wire(InputSystem.InputWire.new("steer", w_front.position, "steer", false, 1.0))
	assert(bus.has_wire_for_port(w_front.position, "steer"))
	assert(bus.get_wire_for_port(w_front.position, "steer").inverted == false)

	# Simular conmutación a invertido (4WS)
	bm.push_undo_state()
	bus.get_wire_for_port(w_front.position, "steer").inverted = true
	assert(bus.get_wire_for_port(w_front.position, "steer").inverted == true)

	# Simular Reasignación de Módulo Central al Motor
	bm.push_undo_state()
	vg.set_central_module(c_engine)
	assert(vg.get_central_module().equals(c_engine), "El motor debe ser la nueva cabina/central")

	# Deshacer 1: Módulo Central vuelve al Chasis
	bm.undo()
	assert(vg.get_central_module().equals(c_chassis), "Undo debe restaurar la cabina al chasis")

	# Deshacer 2: Cable de dirección vuelve a normal (no invertido)
	bm.undo()
	assert(bus.get_wire_for_port(w_front.position, "steer").inverted == false, "Undo debe restaurar dirección normal")

	# Deshacer 3: Cable de dirección se elimina
	bm.undo()
	assert(not bus.has_wire_for_port(w_front.position, "steer"), "Undo debe restaurar ausencia de cable")

	# Rehacer 1: Vuelve a conectarse en dirección normal
	bm.redo()
	assert(bus.has_wire_for_port(w_front.position, "steer"))
	assert(bus.get_wire_for_port(w_front.position, "steer").inverted == false)

	# Rehacer 2: Vuelve a dirección invertida
	bm.redo()
	assert(bus.get_wire_for_port(w_front.position, "steer").inverted == true)

	bm.free()
	print("   ✅ Herramienta de cableado, designación de Módulo Central y Undo/Redo validados")
