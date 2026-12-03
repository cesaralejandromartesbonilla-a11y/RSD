extends SceneTree

const PhysicalHarnessArena = preload("res://tests/physical/physical_harness_arena.gd")
const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")

func _init() -> void:
	print(">>> Verificando carga física y colisiones de physical_harness_arena.tscn...")

	var arena_packed = load("res://tests/physical/physical_harness_arena.tscn") as PackedScene
	if arena_packed == null:
		printerr("FALLO: No se pudo cargar physical_harness_arena.tscn")
		quit(1)
		return

	var arena = arena_packed.instantiate() as PhysicalHarnessArena
	root.add_child(arena)
	if not arena.is_node_ready():
		arena._ready()

	# 1. Verificar existencia de nodos
	assert(arena.track_body != null, "TrackBody no existe")
	assert(arena.goal_area != null, "GoalArea no existe")
	assert(arena.dyno_station != null, "DynoStation no existe")
	assert(arena.dynamic_spawn_node != null, "DynamicSpawnPoint no existe")
	assert(arena.dyno_spawn_node != null, "DynoSpawnPoint no existe")

	# 2. Verificar parámetros físicos
	var track_body: StaticBody3D = arena.track_body
	var pmat = track_body.physics_material_override
	assert(pmat != null, "PhysicsMaterial no configurado en Track")
	assert(is_equal_approx(pmat.friction, 0.8), "Fricción de pista debe ser 0.8")
	print("   ✅ Fricción estándar de pista verificada: %.2f" % pmat.friction)

	# 3. Verificar posición de meta y dyno
	var goal_area: Area3D = arena.goal_area
	var dyno_station: Node3D = arena.dyno_station
	assert(is_equal_approx(goal_area.position.z, -50.0), "GoalArea debe estar en Z = -50.0")
	assert(dyno_station.position.x > 10.0, "DynoStation debe estar separada de la pista principal")
	print("   ✅ Meta a 50m (Z = %.1f) y Estación Dyno (X = %.1f) verificadas" % [goal_area.position.z, dyno_station.position.x])

	# 4. Verificar spawn transforms
	var dyn_xform = arena.get_spawn_transform(HarnessContracts.TestType.DYNAMIC_ACCELERATION_STRAIGHT)
	var dyno_xform = arena.get_spawn_transform(HarnessContracts.TestType.STATIC_GEAR_STRESS)
	assert(dyn_xform is Transform3D, "Transform dynamic debe ser Transform3D")
	assert(dyno_xform is Transform3D, "Transform dyno debe ser Transform3D")
	assert(dyno_xform.origin.x > dyn_xform.origin.x, "Spawn dyno debe estar separado de spawn dinámico")
	print("   ✅ Transforms de spawn calculados correctamente: Dinámico %s | Dyno %s" % [dyn_xform.origin, dyno_xform.origin])

	# 5. Probar cambio dinámico de distancia de meta
	arena.set_goal_distance(80.0)
	assert(is_equal_approx(goal_area.position.z, -80.0), "Meta debe reubicarse a Z = -80.0")
	arena.set_goal_distance(50.0)
	assert(is_equal_approx(goal_area.position.z, -50.0), "Meta debe restablecerse a Z = -50.0")
	print("   ✅ Reubicación paramétrica de GoalArea a 80m y restablecimiento a 50m verificado.")

	print("   ✅ Escena física, colisiones y sensores validados exitosamente.")
	quit(0)
