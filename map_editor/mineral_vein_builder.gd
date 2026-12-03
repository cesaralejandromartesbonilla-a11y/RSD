#==============================================================================
# Archivo: res://map_editor/mineral_vein_builder.gd
# Descripción: Generador morfológico de vetas minerales físicas (Sprint 7.4).
#              Produce afloramientos rocosos multifacéticos con cristales de mena
#              (iron_ore, copper_ore, coal) conectados al grupo "mineral_vein".
#==============================================================================
class_name MineralVeinBuilder
extends RefCounted

const ORE_TYPES: Array[StringName] = [&"iron_ore", &"copper_ore", &"coal"]

## Construye una veta mineral física posicionada en world_pos con pivote en base Y=0.
static func create_vein_node(ore_id: StringName, world_pos: Vector3, seed_val: int = 0) -> StaticBody3D:
	var vein := StaticBody3D.new()
	vein.name = "MineralVein_%s_%d" % [String(ore_id), abs(seed_val)]
	vein.add_to_group("mineral_vein")
	vein.set_meta("resource_id", ore_id)
	vein.set_meta("yield_remaining", 50)
	vein.position = world_pos

	# Colisionador físico envolvente para interacción con taladros y vehículos
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.15
	cyl.height = 1.10
	col.shape = cyl
	col.position = Vector3(0.0, 0.45, 0.0)
	vein.add_child(col)

	# Malla procedural compuesta: zócalo rocoso + cristales de mena facetados
	var mi := MeshInstance3D.new()
	mi.name = "VeinMesh"
	mi.mesh = _build_outcrop_mesh(seed_val)
	mi.material_override = _get_ore_material(ore_id)
	vein.add_child(mi)

	return vein

## Construye una geometría de afloramiento mineral facetada (cero primitivas simples).
static func _build_outcrop_mesh(seed_val: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# 1. Zócalo rocoso piramidal irregular (ligeramente hundido -0.15m para anclaje en pendiente)
	_append_crystal_prism(st, Vector3.ZERO, Vector3(1.15, 0.45, 1.10), Basis.IDENTITY, 6, -0.15)

	# 2. Tres agujas cristalinas inclinadas emergiendo del núcleo rocoso
	for i in range(3):
		var angle_y := (float(i) * TAU / 3.0) + rng.randf_range(-0.35, 0.35)
		var tilt_x := rng.randf_range(0.18, 0.42)
		var basis := Basis(Vector3.UP, angle_y) * Basis(Vector3.RIGHT, tilt_x)
		var offset := Vector3(cos(angle_y) * 0.32, 0.10, sin(angle_y) * 0.32)
		var scale_v := Vector3(
			rng.randf_range(0.28, 0.42),
			rng.randf_range(0.65, 1.05),
			rng.randf_range(0.28, 0.42)
		)
		_append_crystal_prism(st, offset, scale_v, basis, 5, 0.0)

	st.generate_normals()
	return st.commit()

## Agrega un prisma piramidal facetado de `sides` lados al SurfaceTool.
static func _append_crystal_prism(
	st: SurfaceTool,
	origin: Vector3,
	dim: Vector3,
	rot: Basis,
	sides: int,
	base_y: float
) -> void:
	var top_center := origin + rot * Vector3(0.0, dim.y + base_y, 0.0)
	var shoulder_y := base_y + dim.y * 0.72
	var ring_bot: Array[Vector3] = []
	var ring_mid: Array[Vector3] = []

	for i in range(sides):
		var ang := float(i) * TAU / float(sides)
		var cx := cos(ang)
		var cz := sin(ang)
		ring_bot.append(origin + rot * Vector3(cx * dim.x, base_y, cz * dim.z))
		ring_mid.append(origin + rot * Vector3(cx * dim.x * 0.65, shoulder_y, cz * dim.z * 0.65))

	for i in range(sides):
		var next_i := (i + 1) % sides
		# Cara lateral inferior (tronco - devanado CW frontal en Godot)
		st.add_vertex(ring_bot[i])
		st.add_vertex(ring_mid[next_i])
		st.add_vertex(ring_mid[i])

		st.add_vertex(ring_bot[i])
		st.add_vertex(ring_bot[next_i])
		st.add_vertex(ring_mid[next_i])

		# Faceta superior (punta cristalina - devanado CW frontal en Godot)
		st.add_vertex(ring_mid[i])
		st.add_vertex(ring_mid[next_i])
		st.add_vertex(top_center)

## Retorna el material PBR acorde al tipo de mineral.
static func _get_ore_material(ore_id: StringName) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	match ore_id:
		&"iron_ore":
			mat.albedo_color = Color(0.52, 0.34, 0.24)
			mat.metallic = 0.45
			mat.roughness = 0.60
		&"copper_ore":
			mat.albedo_color = Color(0.82, 0.44, 0.18)
			mat.metallic = 0.65
			mat.roughness = 0.45
		&"coal":
			mat.albedo_color = Color(0.14, 0.15, 0.17)
			mat.metallic = 0.10
			mat.roughness = 0.75
		_:
			mat.albedo_color = Color(0.5, 0.5, 0.5)
	return mat
