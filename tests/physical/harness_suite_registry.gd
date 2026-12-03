## harness_suite_registry.gd
## Registro y Catálogo de Perfiles de Ensayo para el Arnés de Validación Física Empírica.
##
## Vincula cada plano del catálogo oficial (BP-01 a BP-05) con su tipo de test físico
## y sus criterios cuantitativos de aceptación.

class_name HarnessSuiteRegistry
extends RefCounted

const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")
const BlueprintManagerScript = preload("res://core/blueprint_manager.gd")
const VehicleValidatorScript = preload("res://core/vehicle_validator.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")

## Retorna la lista oficial de perfiles de prueba para la batería completa
static func get_default_suite() -> Array[HarnessContracts.TestProfile]:
	BlueprintManagerScript.ensure_dir()
	var suite: Array[HarnessContracts.TestProfile] = []

	# ── BP-01: Coche Básico Directo 1:1 ──────────────────────────────────────
	var c1 := HarnessContracts.TestCriteria.new()
	c1.timeout_seconds = 6.0
	c1.min_entry_speed = 7.0
	c1.max_allowed_roll_deg = 25.0
	c1.min_distance_meters = 50.0
	suite.append(HarnessContracts.TestProfile.create(
		"01_Coche_Basico",
		"user://blueprints/01_Coche_Basico.rsd",
		HarnessContracts.TestType.DYNAMIC_ACCELERATION_STRAIGHT,
		c1,
		"Test dinámico de aceleración rectilínea 1:1 en 50m hacia GoalArea3D"
	))

	# ── BP-02: Kart Reducción 3:1 (Gran Par) ──────────────────────────────────
	var c2 := HarnessContracts.TestCriteria.new()
	c2.timeout_seconds = 5.0
	c2.min_entry_speed = 6.0
	c2.max_allowed_roll_deg = 25.0
	c2.min_distance_meters = 50.0
	suite.append(HarnessContracts.TestProfile.create(
		"02_Kart_Reduccion_3_1",
		"user://blueprints/02_Kart_Reduccion_3_1.rsd",
		HarnessContracts.TestType.DYNAMIC_TRANSMISSION_COMPARISON,
		c2,
		"Test dinámico de empuje inicial y aceleración con reducción 3:1 (Torque ×3.0)"
	))

	# ── BP-03: Supercar Overdrive (Alta Velocidad) ───────────────────────────
	var c3 := HarnessContracts.TestCriteria.new()
	c3.timeout_seconds = 7.0
	c3.min_entry_speed = 10.0
	c3.max_allowed_roll_deg = 25.0
	c3.min_distance_meters = 50.0
	suite.append(HarnessContracts.TestProfile.create(
		"03_Supercar_Overdrive",
		"user://blueprints/03_Supercar_Overdrive.rsd",
		HarnessContracts.TestType.DYNAMIC_TRANSMISSION_COMPARISON,
		c3,
		"Test dinámico de velocidad punta con multiplicación overdrive 0.33:1"
	))

	# ── BP-04: Banco Dyno de Estrés de Engranajes ─────────────────────────────
	var c4 := HarnessContracts.TestCriteria.new()
	c4.static_hold_seconds = 3.0
	c4.min_sustained_torque_nm = 200.0
	c4.max_allowed_gear_stress = 1.0
	c4.require_goal_area = false
	suite.append(HarnessContracts.TestProfile.create(
		"04_Dyno_Estres_Engranajes",
		"user://blueprints/04_Dyno_Estres_Engranajes.rsd",
		HarnessContracts.TestType.STATIC_GEAR_STRESS,
		c4,
		"Test estático de banco dyno a par sostenido para verificar integridad mecánica"
	))

	# ── BP-05: Estabilidad y Centro de Gravedad Alto ─────────────────────────
	var c5 := HarnessContracts.TestCriteria.new()
	c5.timeout_seconds = 5.0
	c5.max_allowed_roll_deg = 25.0
	c5.min_distance_meters = 50.0
	suite.append(HarnessContracts.TestProfile.create(
		"05_Estabilidad_Centro_Alto",
		"user://blueprints/05_Estabilidad_Centro_Alto.rsd",
		HarnessContracts.TestType.DYNAMIC_ROLLOVER_STABILITY,
		c5,
		"Test de estabilidad dinámica y umbral de vuelco con centro de masa elevado"
	))

	return suite

## Carga toda la suite por defecto en un HarnessDispatcher
static func populate_dispatcher(dispatcher: Node) -> void:
	if dispatcher == null:
		return
	var suite := get_default_suite()
	for prof in suite:
		dispatcher.call("add_profile", prof)

## Valida la legibilidad, solidez estructural y aptitud mecánica de todos los planos de la suite.
##
## Rigor estricto (Cero evasión / Cero parches):
## - No se admiten excepciones artificiales por tipo de ensayo.
## - Todo vehículo debe cargarse sin errores, tener una estructura unificada sin piezas sueltas
##   ni componentes flotantes (según VehicleValidator), y contar con un tren motriz funcional.
## - Para ensayos dinámicos, se exige además que existan ruedas motrices energizadas.
static func validate_suite_blueprints() -> Dictionary:
	BlueprintManagerScript.ensure_dir()
	var suite := get_default_suite()
	var report := {
		"total": suite.size(),
		"valid": 0,
		"failed": 0,
		"details": []
	}

	for prof in suite:
		var graph: Node = VehicleGraphScript.new()
		var ok_load: bool = bool(BlueprintManagerScript.load_blueprint(prof.blueprint_path, graph))
		var is_structurally_valid := false
		var can_drive := false
		var part_count: int = 0
		var validation_issues: Array[String] = []

		if not ok_load:
			validation_issues.append("Error al abrir o deserializar el archivo de plano desde disco")
		else:
			part_count = int(graph.call("part_count"))
			var val_res = VehicleValidatorScript.validate(graph)
			is_structurally_valid = val_res.is_valid and not val_res.has_blocking_issues()
			if not is_structurally_valid:
				var summary: String = val_res.get_summary()
				if summary.is_empty():
					validation_issues.append("Estructura inválida (faltan motor o ruedas, o existen advertencias bloqueantes)")
				else:
					validation_issues.append(summary)

			# Análisis cinemático del tren motriz
			var all_configs: Array = graph.call("get_all_configs")
			var wheels: Array[PartConfig] = []
			var typed: Array[PartConfig] = []
			for c_raw in all_configs:
				var cfg := c_raw as PartConfig
				if cfg != null:
					typed.append(cfg)
					if PartData.is_wheel(cfg.part_type):
						wheels.append(cfg)

			var pt = PowertrainSolver.solve(typed, wheels)
			if not pt.has_engine:
				validation_issues.append("Sin motor conectado o funcional en el tren motriz")

			var is_dynamic: bool = prof.test_type != HarnessContracts.TestType.STATIC_GEAR_STRESS and prof.test_type != HarnessContracts.TestType.STATIC_BALANCE_COG
			if is_dynamic:
				if pt.powered_wheel_indices.is_empty():
					validation_issues.append("0 ruedas motrices conectadas a la transmisión (el vehículo no puede acelerar)")
				can_drive = is_structurally_valid and pt.has_engine and not pt.powered_wheel_indices.is_empty()
			else:
				# Ensayos estáticos requieren solidez estructural y motor acoplado a engranajes
				can_drive = is_structurally_valid and pt.has_engine

		var item_is_valid: bool = ok_load and can_drive and validation_issues.is_empty()

		var item_report := {
			"name": prof.blueprint_name,
			"path": prof.blueprint_path,
			"loaded": ok_load,
			"part_count": part_count,
			"can_drive": can_drive,
			"test_type": prof.test_type,
			"is_valid": item_is_valid,
			"errors": validation_issues
		}

		if item_is_valid:
			report["valid"] += 1
		else:
			report["failed"] += 1

		report["details"].append(item_report)
		graph.free()

	return report
