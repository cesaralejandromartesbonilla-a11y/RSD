#==============================================================================
# Archivo: res://tests/test_surface_physics_and_mineral_extraction.gd
# Descripción: Suite de validación física empírica para Fase 7.6:
#              Fricción diferenciada (Asfalto vs Hierba vs Barro), resistencia
#              a la rodadura C_rr y extracción minera sobre vetas procedurales.
#==============================================================================
extends SceneTree

const SurfaceDetectorScript = preload("res://driving/surface_material_detector.gd")
const DriveControllerScript = preload("res://driving/drive_controller.gd")
const MineralVeinScript = preload("res://map_editor/mineral_vein_builder.gd")
const BlockExtractorScript = preload("res://factory/machines/block_extractor_controller.gd")

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("TEST FAILED: " + msg)
		assert(cond, msg)
		quit(1)

func _init() -> void:
	print("\n=== RSD Test Suite: Física de Superficies y Extracción Minera (Fase 7.6) ===\n")

	await process_frame
	test_surface_properties_table()
	await test_empirical_braking_asphalt_vs_mud()
	await test_mineral_vein_extraction_integration()

	print("\n=== Todos los tests de Física de Superficies y Extracción pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func test_surface_properties_table() -> void:
	print("[1] Verificando tabla física de coeficientes mu y rodadura C_rr...")
	var asp := SurfaceDetectorScript.get_surface_properties("asphalt")
	var wet := SurfaceDetectorScript.get_surface_properties("wet_asphalt")
	var dirt := SurfaceDetectorScript.get_surface_properties("dirt")
	var grass := SurfaceDetectorScript.get_surface_properties("grass")
	var mud := SurfaceDetectorScript.get_surface_properties("mud")

	_check(is_equal_approx(asp["mu"], 1.05) and is_equal_approx(asp["crr"], 0.012), "Asfalto debe tener mu=1.05, C_rr=0.012")
	_check(is_equal_approx(wet["mu"], 0.80) and is_equal_approx(dirt["mu"], 0.65), "Asfalto húmedo=0.80 y Tierra=0.65")
	_check(is_equal_approx(grass["mu"], 0.45) and is_equal_approx(mud["mu"], 0.35), "Hierba=0.45 y Barro=0.35")
	_check(mud["crr"] > grass["crr"] and grass["crr"] > asp["crr"], "La resistencia a la rodadura debe escalar Asfalto < Hierba < Barro")
	print("   ✅ Coeficientes de adherencia y rodadura validados al 100%")

func _run_braking_trial(surface_type: String, friction_val: float) -> Dictionary:
	var arena := Node3D.new()
	self.root.add_child(arena)

	# Suelo físico de prueba
	var floor_sb := StaticBody3D.new()
	floor_sb.set_meta("surface_type", surface_type)
	floor_sb.set_meta("friction", friction_val)
	if surface_type == "asphalt":
		floor_sb.add_to_group("road")
	else:
		floor_sb.add_to_group("terrain")
	var f_pmat := PhysicsMaterial.new()
	f_pmat.friction = friction_val
	floor_sb.physics_material_override = f_pmat
	var f_col := CollisionShape3D.new()
	var f_box := BoxShape3D.new()
	f_box.size = Vector3(400.0, 1.0, 400.0)
	f_col.shape = f_box
	f_col.position = Vector3(0.0, -0.5, 0.0)
	floor_sb.add_child(f_col)
	arena.add_child(floor_sb)

	# Chasis + 4 Ruedas físicas + DriveController
	var chassis := RigidBody3D.new()
	chassis.mass = 120.0
	chassis.position = Vector3(0.0, 0.8, 0.0)
	chassis.can_sleep = false
	var c_col := CollisionShape3D.new()
	var c_box := BoxShape3D.new(); c_box.size = Vector3(1.6, 0.4, 2.8)
	c_col.shape = c_box
	chassis.add_child(c_col)
	arena.add_child(chassis)

	var wheels: Array[RigidBody3D] = []
	var joints: Array[HingeJoint3D] = []
	var offsets := [Vector3(-1.0, 0.5, -1.1), Vector3(1.0, 0.5, -1.1), Vector3(-1.0, 0.5, 1.1), Vector3(1.0, 0.5, 1.1)]
	for off in offsets:
		var wb := RigidBody3D.new()
		wb.mass = 25.0
		wb.position = off
		wb.can_sleep = false
		var wp := PhysicsMaterial.new()
		wp.friction = 1.2
		wb.physics_material_override = wp
		var w_col := CollisionShape3D.new()
		var w_cyl := CylinderShape3D.new(); w_cyl.radius = 0.5; w_cyl.height = 0.35
		w_col.shape = w_cyl
		w_col.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		wb.add_child(w_col)
		arena.add_child(wb)
		chassis.add_collision_exception_with(wb)
		wheels.append(wb)

		var j := HingeJoint3D.new()
		j.position = off
		j.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		j.node_a = chassis.get_path()
		j.node_b = wb.get_path()
		arena.add_child(j)
		joints.append(j)

	var ctrl := DriveControllerScript.new()
	var empty_steer: Array[HingeJoint3D] = []
	ctrl.setup(chassis, empty_steer, joints, wheels, 2000.0, true)
	arena.add_child(ctrl)

	# Asentar ruedas sobre la superficie
	for _i in range(8):
		await physics_frame

	# Velocidad inicial idéntica hacia adelante (-Z = 18.0 m/s = 64.8 km/h)
	var v0 := Vector3(0.0, 0.0, -18.0)
	chassis.linear_velocity = v0
	for wb in wheels:
		wb.linear_velocity = v0
	var start_z := chassis.global_position.z

	# Simular 1.2 segundos (72 ticks a 60Hz) aplicando frenada máxima vía DriveController
	ctrl.control_override_active = true
	ctrl.override_brake = true
	for _t in range(72):
		await physics_frame

	var dist := absf(chassis.global_position.z - start_z)
	var final_spd := chassis.linear_velocity.length()
	var detected_type: String = ctrl.current_surface_type
	var detected_mu: float = ctrl.current_surface_mu

	self.root.remove_child(arena)
	arena.free()

	return { "dist": dist, "final_spd": final_spd, "type": detected_type, "mu": detected_mu }

func test_empirical_braking_asphalt_vs_mud() -> void:
	print("[2] Verificando distancia de frenado empírica en motor de físicas (Asfalto vs Barro)...")
	var res_asphalt := await _run_braking_trial("asphalt", 1.05)
	var res_mud := await _run_braking_trial("mud", 0.35)

	_check(res_asphalt["type"] == "asphalt" and is_equal_approx(res_asphalt["mu"], 1.05), "Debe detectar Asfalto (mu=1.05)")
	_check(res_mud["type"] == "mud" and is_equal_approx(res_mud["mu"], 0.35), "Debe detectar Barro (mu=0.35)")
	_check(res_asphalt["dist"] < res_mud["dist"], "El vehículo sobre asfalto debe frenar en menor distancia que sobre barro (Asfalto=%.2fm vs Barro=%.2fm)" % [res_asphalt["dist"], res_mud["dist"]])

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Comparativa Empírica de Frenada: Asfalto (mu=1.05) vs Barro (mu=0.35)")
	print("- Evento: Vehículo físico lanzado a 18.0 m/s (64.8 km/h) con frenada continua durante 1.2s")
	print("- Qué pasó: Sobre Asfalto recorrió %.2fm (v_final=%.2fm/s); sobre Barro deslizó %.2fm (v_final=%.2fm/s)" % [res_asphalt["dist"], res_asphalt["final_spd"], res_mud["dist"], res_mud["final_spd"]])
	print("- Por qué pasó: SurfaceMaterialDetector ajustó la fricción física de cada rueda y escaló el par de frenado acorde al coeficiente mu de la superficie detectada")
	print("================================================================================")

func test_mineral_vein_extraction_integration() -> void:
	print("[3] Verificando conexión física BlockExtractorController ↔ Vetas Minerales procedurales...")
	var world := Node3D.new()
	self.root.add_child(world)

	var copper_vein := MineralVeinScript.create_vein_node(&"copper_ore", Vector3(20.0, 0.0, 20.0), 123)
	world.add_child(copper_vein)

	var extractor := BlockExtractorScript.new()
	extractor.require_mineral_vein = true
	extractor.position = Vector3(21.5, 0.5, 20.0) # A 1.5m de la veta (< 4.5m de alcance)
	world.add_child(extractor)

	await process_frame

	var item = extractor.extract_ore()
	_check(item != null, "Extractor posicionado sobre veta de cobre debe extraer un PickableItem")
	_check(item.data != null and item.data.id == &"copper_ore", "La mena extraída debe corresponder exactamente al tipo de veta ('copper_ore')")
	_check(int(copper_vein.get_meta("yield_remaining")) == 49, "La veta debe consumir 1 unidad de reserva tras la extracción")

	# Alejar extractor fuera de rango (sin veta cercana)
	extractor.position = Vector3(-100.0, 0.5, -100.0)
	var empty_item = extractor.extract_ore()
	_check(empty_item == null, "Con require_mineral_vein=true, extractor alejado de vetas no debe generar mena en el vacío")

	if is_instance_valid(item):
		item.free()
	self.root.remove_child(world)
	world.free()
	print("   ✅ Extracción selectiva de menas desde vetas procedurales y consumo de reserva verificados")
