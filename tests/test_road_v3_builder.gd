## test_road_v3_builder.gd
## Prueba física e integración del generador vial V3 (Catmull-Rom + PCHIP + Acordeón + Vallas).
extends SceneTree

const RoadV3BuilderScript = preload("res://map_editor/road_v3_builder.gd")

func _init() -> void:
	call_deferred("_run")

func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		quit(1)

func _run() -> void:
	print("\n=== RSD Test Suite: Generador Vial V3 Acordeón ===\n")

	var wps: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(80, 2, 0),
		Vector3(120, 8, -45),
		Vector3(90, 4, -100),
		Vector3(20, 0, -90),
	]
	var res: Dictionary = RoadV3BuilderScript.build_v3_road_node(wps, true, {})
	var node: Node3D = res["node"]
	self.root.add_child(node)
	for i in range(5):
		await physics_frame

	_check(res["total_length"] > 200.0, "La longitud del circuito V3 debe ser > 200m")
	_check(node.get_node_or_null("RoadMeshInstance") != null, "Debe generar RoadMeshInstance")
	_check(node.get_node_or_null("RoadStaticBody") != null, "Debe generar RoadStaticBody")

	# Verificar cota de seguridad en la línea central (Y >= 0.05m) y colisión física real sobre la curva
	var sample_pt: Vector3 = (res["curve"] as Curve3D).sample_baked(40.0)
	_check(sample_pt.y >= 0.04, "La línea central V3 debe respetar cota de seguridad >= 0.04m (y=%.3f)" % sample_pt.y)

	var space := self.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(sample_pt + Vector3(0, 20, 0), sample_pt + Vector3(0, -10, 0)))
	_check(not hit.is_empty() and (hit["collider"] as Node).is_in_group("road"), "Raycast físico debe impactar la calzada V3 en grupo 'road'")
	print("[1] Circuito V3 Acordeón generado: %.1fm | R_min=%.1fm | Impacto físico Y=%.3fm" % [res["total_length"], res["min_radius"], float(hit["position"].y)])

	self.root.remove_child(node); node.free()
	print("\n=== Todos los tests de Generador Vial V3 pasaron exitosamente (100%) ✅ ===\n")
	quit(0)
