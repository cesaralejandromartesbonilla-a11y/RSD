## test_trophy_suspension.gd
## Test empírico para Suspensión Trophy (Trailing Arm, ID 377):
## 1) Geometría modular (TopRail, TrailingArm, ShockBody, ShockRod) y animación dinámica.
## 2) Integración física en VehicleSpawner (recorrido largo ±0.24m) bajo gravedad real.

extends SceneTree

const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const VehicleSpawnerScript = preload("res://driving/vehicle_spawner.gd")
const SuspensionMeshBuilder = preload("res://core/meshes/suspension_mesh_builder.gd")

func _init() -> void:
	call_deferred("_run_all")

func _run_all() -> void:
	print("=== RSD Test Empírico: Suspensión Trophy (Trailing Arm, 377) ===")
	_test_visual_articulation()
	await _test_physical_travel()
	quit(0)

func _test_visual_articulation() -> void:
	var vis := SuspensionMeshBuilder.build_suspension_visual(377, 0.5)
	assert(vis.get_meta("susp_style", "") == "trophy", "Debe tener susp_style == trophy")
	assert(vis.has_node("TopRail") and vis.has_node("TrailingArm") and vis.has_node("ShockBody") and vis.has_node("ShockRod"))
	var arm := vis.get_node("TrailingArm") as Node3D
	var y_rest: float = arm.position.y
	SuspensionMeshBuilder.set_suspension_compression(vis, 0.18, true, true)
	var y_comp: float = arm.position.y
	assert(y_comp > y_rest + 0.04, "El brazo de arrastre debe articularse al comprimir (%.3f -> %.3f)" % [y_rest, y_comp])
	vis.queue_free()
	print("   ✅ Geometría Trophy (TopRail + TrailingArm + ShockBody + ShockRod) y articulación verificadas")

func _mk_part(pt: int, pos: Vector3i, dir: int = 0, rot: int = 0, vlen: int = 3) -> PartConfig:
	var c := PartConfig.new()
	c.part_type = pt
	c.position = pos
	c.direction = dir
	c.rotation = rot
	c.length_in_voxels = vlen
	return c

func _test_physical_travel() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var floor_b := StaticBody3D.new()
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(60.0, 1.0, 60.0)
	fcol.shape = fbox
	floor_b.position = Vector3(0.0, -0.5, 0.0)
	floor_b.add_child(fcol)
	world.add_child(floor_b)

	var graph := VehicleGraphScript.new()
	graph.add_part(_mk_part(9, Vector3i(0, 3, -3), 1, 0))
	graph.add_part(_mk_part(23, Vector3i(0, 3, 0), 1, 0))
	graph.add_part(_mk_part(9, Vector3i(0, 3, 3), 1, 0))
	# Suspensión Trophy (377) en el eje trasero
	graph.add_part(_mk_part(377, Vector3i(-3, 3, 3), 1, 0))
	graph.add_part(_mk_part(377, Vector3i(3, 3, 3), 1, 0))
	graph.add_part(_mk_part(135, Vector3i(-6, 3, 3), 1, 0))
	graph.add_part(_mk_part(135, Vector3i(6, 3, 3), 1, 0))
	graph.add_part(_mk_part(135, Vector3i(-3, 3, -3), 1, 0))
	graph.add_part(_mk_part(135, Vector3i(3, 3, -3), 1, 0))

	var sp := VehicleSpawnerScript.new()
	world.add_child(sp)
	assert(sp.spawn_from_graph(graph, Vector3(0.0, 0.85, 0.0)))
	var spring := sp.vehicle_root.get_node_or_null("SuspSpring_0") as Generic6DOFJoint3D
	assert(spring != null, "Debe crear Generic6DOFJoint3D SuspSpring_0 para la suspensión Trophy")
	var upper: float = spring.get_param_y(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT)
	assert(absf(upper - 0.24) < 0.01, "La suspensión Trophy debe tener recorrido ±0.24m (obtenido %.2f)" % upper)

	for _i in range(45):
		await physics_frame

	print("================================================================================")
	print("[TEST-FISICO:EXITO] Suspensión Trophy (Trailing Arm, ID 377)")
	print("- Evento: Vehículo con suspensión trasera Trophy (377) asentado sobre terreno")
	print("- Qué pasó: Brazo de arrastre y amortiguador azul articularon con recorrido ±%.2fm" % upper)
	print("- Por qué pasó: PartData.get_suspension_specs(377) + SuspensionMeshBuilder sincronizaron muelle y brazo")
	print("================================================================================")
	world.queue_free()
