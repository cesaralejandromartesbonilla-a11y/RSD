## test_aerodynamics_and_fluids.gd
## Test suite para el Precálculo de Aerodinámica y Física de Fluidos (Túnel de Viento Virtual - Etapa 4).
## Valida:
##   1. Contenedor FluidStats y cálculo analítico instantáneo O(1) de fuerzas (Drag y Downforce)
##   2. Validador Aerodinámico: proyección de rayos frontales, cálculo de área A y coeficiente Cd
##   3. Detección de carga vertical (Downforce Cl) en alerones y vigas inclinadas
##   4. Memoria del Validador y Punto de Cambio (cambios internos vs externos)
##   5. Validador de Flotabilidad (Principio de Arquímedes e Hidrodinámica)
##   6. Integración física en DriveController y visualización 3D en AeroVisualizer

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const FluidStats = preload("res://core/fluid_stats.gd")
const BaseValidator = preload("res://core/validators/base_validator.gd")
const AerodynamicsValidator = preload("res://core/validators/aerodynamics_validator.gd")
const BuoyancyValidator = preload("res://core/validators/buoyancy_validator.gd")
const AeroVisualizer = preload("res://building/aero_visualizer.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")

func _init() -> void:
	print("\n=== RSD Test Suite: Aerodinámica y Física de Fluidos (Túnel de Viento Virtual - Etapa 4) ===")

	_test_fluid_stats_instant_forces()
	_test_aerodynamics_validator_and_cd()
	_test_downforce_and_spoilers()
	_test_change_point_and_partial_recalculation()
	_test_buoyancy_validator_archimedes()
	_test_drive_controller_aero_forces()
	_test_aero_visualizer_streamlines()
	_test_dirty_wake_turbulence_and_wing_penalty()
	_test_modular_aero_plates_by_orientation()

	print("\n=== Todos los tests de Aerodinámica y Fluidos pasaron exitosamente (100%) ✅ ===\n")
	quit(0)

func _test_fluid_stats_instant_forces() -> void:
	print("\n[1] Verificando FluidStats y cálculo O(1) de fuerzas instantáneas...")
	var stats := FluidStats.new()
	stats.frontal_area = 1.2        # 1.2 m²
	stats.drag_coefficient = 0.40    # Cd = 0.40
	stats.downforce_coefficient = 0.80 # Cl = 0.80

	# A velocidad 0: fuerzas deben ser nulas
	var aero_0 := stats.compute_aero_forces(Vector3.ZERO)
	assert(aero_0["drag_force"] == Vector3.ZERO)
	assert(aero_0["downforce"] == Vector3.ZERO)
	assert(aero_0["aerodynamic_drag_newtons"] == 0.0)

	# A 72 km/h (20 m/s hacia adelante, eje -Z)
	var v_20 := Vector3(0, 0, -20.0)
	var aero_20 := stats.compute_aero_forces(v_20)
	# F_drag = 0.5 * 1.225 * 0.40 * 1.2 * 20² = 0.5 * 1.225 * 0.40 * 1.2 * 400 = 117.6 N
	var expected_drag := 0.5 * 1.225 * 0.40 * 1.2 * 400.0
	assert(is_equal_approx(aero_20["aerodynamic_drag_newtons"], expected_drag), "Arrastre esperado ~117.6 N")
	# El arrastre debe oponerse a la velocidad (hacia +Z)
	assert(aero_20["drag_force"].z > 0.0, "Fuerza de arrastre debe frenar el avance en Z")

	# Downforce a 20 m/s: F_down = 0.5 * 1.225 * 0.80 * 1.2 * 400 = 235.2 N hacia abajo (-Y)
	var expected_down := 0.5 * 1.225 * 0.80 * 1.2 * 400.0
	assert(is_equal_approx(aero_20["downforce_newtons"], expected_down), "Downforce esperado ~235.2 N")
	assert(aero_20["downforce"].y < 0.0, "Carga vertical debe empujar el vehículo hacia el suelo (-Y)")

	print("   ✅ Fuerzas de arrastre y sustentación negativa calculadas analíticamente con exactitud")

func _test_aerodynamics_validator_and_cd() -> void:
	print("\n[2] Verificando AerodynamicsValidator sobre vehículo bloque vs aerodinámico...")
	var vg = VehicleGraphScript.new()
	var val = AerodynamicsValidator.new()

	# Caso A: Ladrillo plano (bloque frontal perpendicular)
	var flat_block := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0), 0)
	vg.add_part(flat_block)

	var res: int = val.validate(vg)
	assert(res == BaseValidator.ValidationStatus.OK)
	assert(val.fluid_stats.frontal_area > 0.0, "Área frontal debe ser mayor a 0")
	assert(val.fluid_stats.drag_coefficient >= 1.0, "Bloque plano debe tener alto coeficiente Cd (>= 1.0)")
	assert(val.streamlines.size() > 0, "Debe generar estelas de raycast")

	# Caso B: Cuña aerodinámica (viga inclinada a 45 grados)
	var vg_aero = VehicleGraphScript.new()
	var wedge := PartConfig.make(PartEnums.PartType.PART_BEAM_45X2, Vector3i(0, 0, 0), 0)
	vg_aero.add_part(wedge)

	val.validate(vg_aero)
	assert(val.fluid_stats.drag_coefficient < 0.8, "Viga a 45° debe tener coeficiente Cd significativamente menor")

	print("   ✅ Detección de silueta frontal y coeficientes de arrastre por forma validados")

func _test_downforce_and_spoilers() -> void:
	print("\n[3] Verificando detección de carga vertical (Downforce) en alerones/spoilers...")
	var vg = VehicleGraphScript.new()
	var val = AerodynamicsValidator.new()

	# Chasis con viga inclinada montada como alerón
	var c1 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0))
	var spoiler := PartConfig.make(PartEnums.PartType.PART_BEAM_45X3, Vector3i(0, 3, 3))
	vg.add_part(c1)
	vg.add_part(spoiler)

	val.validate(vg)
	assert(val.fluid_stats.downforce_coefficient > 0.0, "Alerón debe aportar coeficiente de downforce positivo")

	# Verificar que al menos una estela tiene componente de desvío de downforce
	var has_down_streamline: bool = false
	for s in val.streamlines:
		if s.get("downforce", 0.0) > 0.0:
			has_down_streamline = true
			break
	assert(has_down_streamline, "Debe existir al menos una estela deflectora de alerón")

	print("   ✅ Generación de downforce en alerones verificada")

func _test_change_point_and_partial_recalculation() -> void:
	print("\n[4] Verificando Memoria del Validador y Punto de Cambio (Punto 4.2 y 5 del diseño)...")
	var vg = VehicleGraphScript.new()
	var val = AerodynamicsValidator.new()

	# Vehículo con bloque frontal expuesto en Z=0 y engranaje interno en Z=3 protegido detrás
	var front_block := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0))
	var internal_gear := PartConfig.make(PartEnums.PartType.PART_GEAR_8, Vector3i(0, 0, 3))
	vg.add_part(front_block)
	vg.add_part(internal_gear)

	val.validate(vg)
	var initial_hash: int = val.last_graph_hash
	var initial_cd: float = val.fluid_stats.drag_coefficient

	# Comprobación A: Si el grafo no cambió, validate() retorna de inmediato
	assert(val.validate(vg) == BaseValidator.ValidationStatus.OK)
	assert(val.last_graph_hash == initial_hash)

	# Comprobación B: Modificar el engranaje INTERNO no debe afectar la aerodinámica frontal (Punto de cambio)
	var new_internal_gear := PartConfig.make(PartEnums.PartType.PART_GEAR_24, Vector3i(0, 0, 3))
	assert(not val.is_affected_by_change([new_internal_gear]), "Engranaje oculto detrás no debe activar recálculo aerodinámico")

	# Comprobación C: Modificar el bloque FRONTAL sí activa el punto de cambio
	assert(val.is_affected_by_change([front_block]), "Modificación de pieza frontal expuesta debe activar recálculo")

	print("   ✅ Memoria del validador y discriminación por Punto de Cambio validadas al 100%")

func _test_buoyancy_validator_archimedes() -> void:
	print("\n[5] Verificando BuoyancyValidator (Principio de Arquímedes y Flotabilidad)...")
	var val_buoyancy = BuoyancyValidator.new()

	# Caso Ligero: 1 bloque de chasis (masa = 15 kg, volumen = 27 micro-voxeles * (0.1667)³ = 0.125 m³ = 125 kg agua)
	var vg_light = VehicleGraphScript.new()
	var ch := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 0, 0))
	vg_light.add_part(ch)

	var st_light: int = val_buoyancy.validate(vg_light)
	assert(st_light == BaseValidator.ValidationStatus.OK)
	assert(val_buoyancy.fluid_stats.is_floating == true, "Bloque ligero de 15 kg con 125 kg de desplazamiento debe flotar")
	assert(val_buoyancy.fluid_stats.displaced_volume > 0.10, "Volumen desplazado ~0.125 m³")

	# Caso Pesado: 10 bloques de peso de 100 kg cada uno en volumen reducido
	var vg_heavy = VehicleGraphScript.new()
	for i in range(10):
		var w := PartConfig.make(PartEnums.PartType.PART_WEIGHT_100, Vector3i(0, i * 3, 0))
		vg_heavy.add_part(w)

	var st_heavy: int = val_buoyancy.validate(vg_heavy)
	assert(st_heavy == BaseValidator.ValidationStatus.WARNING)
	assert(val_buoyancy.fluid_stats.is_floating == false, "Vehículo de 1000 kg con volumen reducido debe hundirse")

	print("   ✅ Flotabilidad hidrostática y cálculo de volumen desalojado verificados")

func _test_drive_controller_aero_forces() -> void:
	print("\n[6] Verificando integración física de aerodinámica en DriveController...")
	var test_root := Node3D.new()
	self.root.add_child(test_root)
	var spawner := VehicleSpawnerScript.new()
	test_root.add_child(spawner)

	var vg = VehicleGraphScript.new()
	var c1 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, 0))
	var c2 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, -3))
	var c3 := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i(0, 3, 3))
	var eng := PartConfig.make(PartEnums.PartType.PART_MOTOR_ELECTRO_1, Vector3i(0, 3, 0))
	var ax_f := PartConfig.make(PartEnums.PartType.PART_AXIS_1X3, Vector3i(0, 3, -3), 1, 0, 7)
	var ax_r := PartConfig.make(PartEnums.PartType.PART_AXIS_1X3, Vector3i(0, 3, 3), 1, 0, 7)
	var w_fl := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-3, 3, -3), 1)
	var w_fr := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 3, -3), 1)
	var w_rl := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(-3, 3, 3), 1)
	var w_rr := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(3, 3, 3), 1)

	vg.add_part(c1)
	vg.add_part(c2)
	vg.add_part(c3)
	vg.add_part(eng)
	vg.add_part(ax_f)
	vg.add_part(ax_r)
	vg.add_part(w_fl)
	vg.add_part(w_fr)
	vg.add_part(w_rl)
	vg.add_part(w_rr)

	assert(spawner.spawn_from_graph(vg, Vector3.ZERO))
	var ctrl: DriveController = spawner.drive_controller
	assert(ctrl != null)
	assert(ctrl.fluid_stats != null, "DriveController debe tener FluidStats precargado")
	assert(ctrl.fluid_stats.frontal_area > 0.0, "Área frontal precargada debe ser positiva")

	# Simular avance del chasis a 100 km/h (27.78 m/s)
	ctrl.chassis.linear_velocity = Vector3(0, 0, -27.78)
	ctrl._physics_process(0.016)

	assert(ctrl.aero_drag_newtons > 0.0, "A 100 km/h debe reportarse arrastre aerodinámico en Newtons")
	assert(ctrl.aero_telemetry_display.contains("Drag:"), "Telemetría debe formatear 'Drag:'")

	spawner.despawn()
	self.root.remove_child(test_root)
	test_root.free()
	print("   ✅ Aplicación física de aerodinámica en tiempo de marcha verificada")

func _test_aero_visualizer_streamlines() -> void:
	print("\n[7] Verificando generación y renderizado 3D de estelas en AeroVisualizer...")
	var visualizer := AeroVisualizer.new()
	visualizer._ready()
	visualizer.visible = true

	var test_streamlines: Array[Dictionary] = [
		{
			"points": [Vector3(0, 0, -5), Vector3(0, 0, 0), Vector3(0, 1, 2)],
			"cd": 1.05,
			"is_hit": true,
			"downforce": 0.0,
			"part_hash": 123
		},
		{
			"points": [Vector3(1, 0, -5), Vector3(1, 0, 0), Vector3(1, -1, 1)],
			"cd": 0.35,
			"is_hit": true,
			"downforce": 1.2,
			"part_hash": 456
		},
		{
			"points": [Vector3(2, 0, -5), Vector3(2, 0, 5)],
			"cd": 0.0,
			"is_hit": false,
			"downforce": 0.0,
			"part_hash": 0
		}
	]

	visualizer.update_visuals(test_streamlines)
	assert(visualizer._streamline_container.get_child_count() > 0, "Debe generar mallas de líneas 3D para las estelas")

	visualizer.clear_visuals()
	assert(visualizer._streamline_container.get_child_count() == 0, "clear_visuals debe retirar todas las mallas")

	visualizer.free()
	print("   ✅ Generación de líneas y estelas 3D en AeroVisualizer validada")

func _test_dirty_wake_turbulence_and_wing_penalty() -> void:
	print("\n[8] Verificando objetos aerodinámicamente sucios (ruedas/engranajes) y pérdida de eficiencia por estela turbulenta...")
	var val := AerodynamicsValidator.new()

	# Caso 1: Alerón en aire limpio (flujo laminar directo)
	var vg_clean := VehicleGraphScript.new()
	var spoiler_clean := PartConfig.make(PartEnums.PartType.PART_AERO_PLATE_1X2, Vector3i(0, 3, 3), 0, 0)
	vg_clean.add_part(spoiler_clean)
	val.validate(vg_clean)

	var clean_downforce: float = val.fluid_stats.downforce_coefficient
	assert(clean_downforce > 1.0, "Alerón en aire limpio debe generar downforce completo (~1.20)")
	var clean_turbulent_count: int = 0
	for s in val.streamlines:
		if s.get("is_turbulent", false):
			clean_turbulent_count += 1
	assert(clean_turbulent_count == 0, "No debe haber estelas turbulentas en aire limpio")

	# Caso 2: Mismo alerón colocado detrás de una rueda descubierta (objeto sucio)
	var vg_dirty := VehicleGraphScript.new()
	var wheel := PartConfig.make(PartEnums.PartType.PART_WHEEL_STREET_1, Vector3i(0, 3, 0), 1)
	var spoiler_wake := PartConfig.make(PartEnums.PartType.PART_AERO_PLATE_1X2, Vector3i(0, 3, 3), 0, 0)
	vg_dirty.add_part(wheel)
	vg_dirty.add_part(spoiler_wake)
	val.validate(vg_dirty)

	var dirty_downforce: float = val.fluid_stats.downforce_coefficient
	# El downforce se degrada por el aire turbulento desprendido de la rueda
	assert(dirty_downforce < clean_downforce * 0.60, "Downforce debe degradarse drásticamente detrás de una rueda descubierta")
	var dirty_turbulent_count: int = 0
	for s in val.streamlines:
		if s.get("is_turbulent", false):
			dirty_turbulent_count += 1
	assert(dirty_turbulent_count > 0, "Debe registrar estelas turbulentas (is_turbulent = true) tras la rueda")

	# Caso 3: Carenado / Morro frontal colocado delante de la rueda (blindaje aerodinámico)
	var vg_shielded := VehicleGraphScript.new()
	var front_fairing := PartConfig.make(PartEnums.PartType.PART_AERO_PLATE_1X2, Vector3i(0, 3, -3), 1, 3) # Bumper / fairing en Z = -3
	vg_shielded.add_part(front_fairing)
	vg_shielded.add_part(wheel)
	vg_shielded.add_part(spoiler_wake)
	val.validate(vg_shielded)

	# El carenado desvía el aire y protege la columna posterior de desprendimiento caótico
	var shielded_streamline_turbulent: bool = false
	for s in val.streamlines:
		var pts: Array = s.get("points", [])
		if not pts.is_empty() and is_equal_approx(pts[0].x, 0.0) and is_equal_approx(pts[0].y, 3.0 * PartData.MICRO_CELL_SIZE):
			shielded_streamline_turbulent = s.get("is_turbulent", false)
			break
	assert(not shielded_streamline_turbulent, "El rayo alineado con el carenado frontal debe estar blindado de turbulencia")

	print("   ✅ Detección de aire sucio, penalización de carga en alerones y blindaje frontal validados")

func _test_modular_aero_plates_by_orientation() -> void:
	print("\n[9] Verificando superficies aerodinámicas modulares sin orientación fija (Plancha como Alerón, Difusor, Suelo, Deriva)...")
	var val := AerodynamicsValidator.new()

	# Configuración A: Plancha como Alerón trasero (elevada en Y=3, Z=3)
	var vg_wing := VehicleGraphScript.new()
	var plate_wing := PartConfig.make(PartEnums.PartType.PART_AERO_PLATE_1X2, Vector3i(0, 3, 3), 0, 0)
	vg_wing.add_part(plate_wing)
	val.validate(vg_wing)
	assert(val.fluid_stats.downforce_coefficient >= 1.0, "Plancha orientada como alerón debe generar alta sustentación negativa (Downforce)")

	# Configuración B: Misma plancha como Suelo Plano / Undertray (en la base Y=0)
	var vg_floor := VehicleGraphScript.new()
	var plate_floor := PartConfig.make(PartEnums.PartType.PART_AERO_PLATE_1X2, Vector3i(0, 0, 0), 0, 0)
	vg_floor.add_part(plate_floor)
	val.validate(vg_floor)
	assert(val.fluid_stats.drag_coefficient <= 0.06, "Plancha orientada como suelo plano debe presentar mínimo arrastre Cd <= 0.06")

	# Configuración C: Misma plancha como Deriva / Refuerzo Lateral / Endplate (rotada 90° con normal en X)
	var vg_fin := VehicleGraphScript.new()
	var plate_fin := PartConfig.make(PartEnums.PartType.PART_AERO_PLATE_1X2, Vector3i(0, 0, 0), 0, 1) # Normal = -X
	vg_fin.add_part(plate_fin)
	val.validate(vg_fin)
	assert(val.fluid_stats.drag_coefficient <= 0.06, "Plancha vertical como endplate debe presentar mínimo arrastre")
	assert(val.fluid_stats.downforce_coefficient == 0.0, "Endplate vertical no debe generar carga vertical")

	# Configuración D: Misma plancha como Parachoques Frontal perpendicular (normal contra el viento -Z)
	var vg_bumper := VehicleGraphScript.new()
	var plate_bumper := PartConfig.make(PartEnums.PartType.PART_AERO_PLATE_1X2, Vector3i(0, 0, 0), 1, 3) # Normal = -Z
	vg_bumper.add_part(plate_bumper)
	val.validate(vg_bumper)
	assert(val.fluid_stats.drag_coefficient >= 1.0, "Plancha frontal perpendicular debe generar alto arrastre frontal (Cd >= 1.0)")

	# Configuración E: Misma plancha como Difusor trasero (en base Y=0, Z=3 orientada hacia la zaga)
	var vg_diffuser := VehicleGraphScript.new()
	var plate_diff := PartConfig.make(PartEnums.PartType.PART_AERO_PLATE_1X2, Vector3i(0, 0, 3), 2, 0) # SOUTH en Z=3
	vg_diffuser.add_part(plate_diff)
	val.validate(vg_diffuser)
	assert(val.fluid_stats.downforce_coefficient >= 0.70, "Plancha como difusor trasero debe generar succión de efecto suelo")
	assert(val.fluid_stats.drag_coefficient <= 0.15, "Difusor debe tener bajo arrastre Cd <= 0.15")

	print("   ✅ Superficie modular polivalente validada: misma pieza asume alerón, difusor, suelo o deriva según su orientación")
