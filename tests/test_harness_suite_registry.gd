extends SceneTree

const HarnessSuiteRegistry = preload("res://tests/physical/harness_suite_registry.gd")
const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")
const BlueprintManagerScript = preload("res://core/blueprint_manager.gd")

func _init() -> void:
	print(">>> Verificando registro y validación de suite de planos (harness_suite_registry.gd)...")

	# 1. Asegurar instalación de presets en user://blueprints
	BlueprintManagerScript.ensure_dir()

	# 2. Obtener suite oficial
	var suite = HarnessSuiteRegistry.get_default_suite()
	assert(suite.size() == 5, "La suite oficial debe contener exactamente 5 perfiles (BP-01 a BP-05)")
	print("   ✅ Suite oficial contiene 5 perfiles:")
	for prof: HarnessContracts.TestProfile in suite:
		var type_name = HarnessContracts.HarnessResult._get_test_type_name(prof.test_type)
		print("       • [%s] -> %s" % [prof.blueprint_name, type_name])

	# 3. Validar legibilidad y consistencia de todos los planos
	print("\n--- Validando planos en disco con VehicleValidator ---")
	var report = HarnessSuiteRegistry.validate_suite_blueprints()
	print("Total: %d | Válidos: %d | Fallidos: %d" % [report["total"], report["valid"], report["failed"]])

	for detail: Dictionary in report["details"]:
		print("   Plano '%s': Cargado=%s | Piezas=%d | Conducible=%s" % [
			detail["name"], detail["loaded"], detail["part_count"], detail["can_drive"]
		])
		if not detail["errors"].is_empty():
			print("       Errores: %s" % str(detail["errors"]))

	assert(report["valid"] == 5, "Todos los 5 planos deben ser válidos y legibles")
	assert(report["failed"] == 0, "No debe haber ningún plano fallido")

	print("\n>>> ✅ harness_suite_registry.gd verificado y validado con éxito.")
	quit(0)
