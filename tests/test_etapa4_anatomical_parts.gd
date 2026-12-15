## test_etapa4_anatomical_parts.gd
## Verifica Etapa 4: Suspensiones helicoidales dinámicas, Frenos, Pistones y Asiento/Cabina.

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const SuspensionMeshBuilder = preload("res://core/meshes/suspension_mesh_builder.gd")

func _init() -> void:
	print("\n=== RSD Etapa 4: Piezas Mecánicas Articuladas y Cabina ===")

	# 1. Suspensión de 4 brazos + cardán central de 1 bloque exacto
	var v_susp := PartMeshFactory.create_visual_node(PartConfig.make(39, Vector3i.ZERO), 0.5)
	for a_idx in range(4):
		assert(v_susp.has_node("Arm_%d" % a_idx), "Suspensión debe tener 4 brazos (Arm_%d)" % a_idx)
	assert(v_susp.has_node("CardanPivot/CardanRotator/CardanShaft"), "Suspensión debe tener cardán central CardanShaft")
	assert(v_susp.has_node("UJoint_0") and v_susp.has_node("UJoint_1"), "Cardán debe tener 2 juntas universales")
	assert(v_susp.has_node("MountInner") and v_susp.has_node("MountOuter"), "Debe tener placas extremas")
	SuspensionMeshBuilder.set_suspension_compression(v_susp, 0.5)
	var outer := v_susp.get_node("MountOuter") as Node3D
	assert(outer.position.y > 0.01, "La horquilla exterior debe articular verticalmente")
	v_susp.free()
	print("   ✅ Suspensión de 4 brazos + cardán central (1 bloque) verificada")

	# 2. Freno de disco con pinza y puerto hidráulico
	var v_brk := PartMeshFactory.create_visual_node(PartConfig.make(235, Vector3i.ZERO), 0.5)
	assert(v_brk.has_node("Port_hydraulic_in"), "Freno debe exponer Port_hydraulic_in")
	v_brk.free()

	# 3. Pistón hidráulico telescópico
	var v_pst := PartMeshFactory.create_visual_node(PartConfig.make(92, Vector3i.ZERO), 0.5)
	assert(v_pst.has_node("PistonRod"), "Pistón debe tener vástago PistonRod")
	v_pst.free()

	# 4. Asiento / Cabina con volante
	var v_seat := PartMeshFactory.create_visual_node(PartConfig.make(27, Vector3i.ZERO), 0.5)
	assert(v_seat.get_child_count() >= 4, "Asiento debe tener base, respaldo, columna y volante")
	v_seat.free()
	print("   ✅ Frenos, pistones telescópicos y cabina con volante verificados")

	print("=== Etapa 4 verificada al 100% ✅ ===\n")
	quit(0)
