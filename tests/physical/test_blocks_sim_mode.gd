## test_blocks_sim_mode.gd
## Verifica que los bloques de fuerza (PartTypes 380..399) se instancian en el
## modo SIMULACIÓN, no sólo en Arcade.
##
##   1. `physics_mode = "sim"` + vehículo con un jet 380 → block_providers NO vacío.
##   2. `physics_mode = "sim"` + vehículo sin piezas nuevas → block_providers vacío.
##   3. En ambos casos el vehículo se construye sin errores (chasis + controller).
##
## Nada de PASS hardcodeado: las tres comprobaciones dependen de lo que el
## spawner real produce al ejecutarse.
##
## Ejecutar:
##   <godot> --headless --script tests/physical/test_blocks_sim_mode.gd

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")
const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

## PartType del jet de propulsión (track T1). Es un bloque de fuerza con
## provider registrado, así que sirve como canario del hook.
const JET_PART_TYPE: int = 380

var _failures: int = 0

func _init() -> void:
	print("=== Blocks en modo Sim (380..399) ===")
	_test_registry_precondition()
	var with_jet: Dictionary = await _spawn_sim_vehicle(true)
	var without_jet: Dictionary = await _spawn_sim_vehicle(false)
	_test_jet_instantiates(with_jet)
	_test_plain_vehicle_stays_clean(without_jet)
	_finish()

# ─── 0. Precondición: el jet realmente tiene provider ──────────────────────
## Si esto falla, el test no está midiendo el hook del spawner sino un
## registro vacío, y las dos comprobaciones siguientes serían engañosas.
func _test_registry_precondition() -> void:
	_check(
		"BlockRegistry tiene provider para PartType %d" % JET_PART_TYPE,
		BlockRegistry.has_provider(JET_PART_TYPE)
	)

# ─── Construcción de grafos ───────────────────────────────────────────────
## Chasis 4x4 conectado (misma topología que test_arcade_mode_trailmakers).
## `with_force_block` añade un jet 380 sobre el chasis.
func _build_graph(with_force_block: bool) -> Node:
	var g := VehicleGraphScript.new()
	# Vigas del chasis (0,3,-6)..(0,3,3)
	g.add_part(PartConfig.make(9, Vector3i(0, 3, -6), 1, 0))
	g.add_part(PartConfig.make(9, Vector3i(0, 3, -3), 0, 0))
	g.add_part(PartConfig.make(9, Vector3i(0, 3, 0), 0, 0))
	g.add_part(PartConfig.make(9, Vector3i(0, 3, 3), 1, 0))
	# Motor + ejes de tracción
	g.add_part(PartConfig.make(260, Vector3i(0, 3, 6), 1, 0))   # V-Engine trasero
	g.add_part(PartConfig.make(15, Vector3i(0, 3, -6), 1, 0, 7))
	g.add_part(PartConfig.make(172, Vector3i(0, 3, 6), 1, 0, 13))
	# Ruedas delanteras / traseras
	for wx in [-3, 3]:
		g.add_part(PartConfig.make(135, Vector3i(wx, 3, -6), 1, 0))
	for wx_r in [-6, 6]:
		g.add_part(PartConfig.make(135, Vector3i(wx_r, 3, 6), 1, 0))
	# Bloque de fuerza opcional, montado encima para no colisionar con el chasis.
	if with_force_block:
		var added: bool = g.add_part(PartConfig.make(JET_PART_TYPE, Vector3i(0, 6, 0), 0, 0))
		if not added:
			_fail("No se pudo colocar el jet %d en el grafo" % JET_PART_TYPE)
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

# ─── Spawn en modo sim ────────────────────────────────────────────────────
## Devuelve { "ok": bool, "providers": int, "provider_ids": Array[String] }
func _spawn_sim_vehicle(with_force_block: bool) -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	_add_flat_ground(world)

	var spawner := VehicleSpawnerScript.new()
	spawner.physics_mode = "sim"
	world.add_child(spawner)

	var graph := _build_graph(with_force_block)
	var spawned: bool = spawner.spawn_from_graph(graph, Vector3(0.0, 0.35, 0.0))

	# El spawner construye todo síncronamente, pero los cuerpos deben entrar
	# al espacio físico de Jolt antes de tocar física (2 frames de margen).
	await physics_frame
	await physics_frame

	var result: Dictionary = {
		"ok": false,
		"providers": -1,
		"provider_ids": [] as Array[String],
		"has_chassis": false,
		"has_controller": false,
	}

	if not spawned:
		_fail("spawn_from_graph() devolvió false (with_force_block=%s)" % str(with_force_block))
		world.queue_free()
		return result

	var chassis: RigidBody3D = spawner.chassis
	var ctrl = spawner.drive_controller
	result["has_chassis"] = chassis != null and is_instance_valid(chassis)
	result["has_controller"] = ctrl != null and is_instance_valid(ctrl)

	if result["has_controller"]:
		var providers: Array = ctrl.block_providers
		result["providers"] = providers.size()
		for p in providers:
			if p != null and p.has_method("get_provider_id"):
				result["provider_ids"].append(str(p.get_provider_id()))
	result["ok"] = result["has_chassis"] and result["has_controller"]

	world.queue_free()
	return result

# ─── 1. Con pieza de fuerza en sim → providers instanciados ───────────────
func _test_jet_instantiates(r: Dictionary) -> void:
	_check("Sim + jet %d: vehículo construido (chassis + DriveController)" % JET_PART_TYPE,
		r.get("ok", false))
	_check("Sim + jet %d: block_providers NO está vacío (n=%d, ids=%s)" % [
			JET_PART_TYPE, int(r.get("providers", -1)), str(r.get("provider_ids", []))],
		int(r.get("providers", -1)) > 0)
	_check("Sim + jet %d: el provider reporta un id propio" % JET_PART_TYPE,
		(r.get("provider_ids", []) as Array).size() > 0
			and str((r.get("provider_ids", []) as Array)[0]) != "base")

# ─── 2. Sin piezas nuevas en sim → comportamiento intacto ────────────────
func _test_plain_vehicle_stays_clean(r: Dictionary) -> void:
	_check("Sim sin piezas nuevas: vehículo construido (chassis + DriveController)",
		r.get("ok", false))
	_check("Sim sin piezas nuevas: block_providers vacío (n=%d)" % int(r.get("providers", -1)),
		int(r.get("providers", -1)) == 0)

# ─── Helpers ──────────────────────────────────────────────────────────────
func _check(label: String, ok: bool) -> void:
	if ok:
		print("  [OK] %s" % label)
	else:
		print("  [FAIL] %s" % label)
		_failures += 1

func _fail(msg: String) -> void:
	print("  [FAIL] %s" % msg)
	_failures += 1

func _finish() -> void:
	if _failures == 0:
		print("\n[PASS] Blocks en modo Sim OK")
		quit(0)
	else:
		print("\n[FAILED] %d comprobación(es)" % _failures)
		quit(1)
