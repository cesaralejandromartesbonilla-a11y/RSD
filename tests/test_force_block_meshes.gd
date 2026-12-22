## test_force_block_meshes.gd
## Verifica la identidad visual de los 20 bloques de fuerza (PartTypes 380..399):
##   1. Cada tipo devuelve un Node3D con al menos un MeshInstance3D.
##   2. Tipos fuera de rango devuelven null.
##   3. Tipos distintos producen geometría distinta (AABB o conteo de hijos).
##   4. Regresión: create_visual_node() sigue funcionando para piezas existentes.

extends SceneTree

const ForceBlocksMeshes = preload("res://core/meshes/force_blocks_meshes.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const PartConfig = preload("res://core/part_config.gd")

const CELL: float = 0.5
const FORCE_TYPES: Array[int] = [
	380, 381, 382, 383, 384,
	385, 386, 387,
	388, 389, 390,
	391, 392, 393,
	394, 395, 396, 397, 398, 399,
	400, 401, 402,
]

var _failures: int = 0

func _init() -> void:
	print("\n=== RSD Force Block Meshes Tests ===")
	_test_all_types_have_mesh()
	_test_out_of_range_returns_null()
	_test_types_are_distinct()
	_test_factory_regression()
	_finish()

func _finish() -> void:
	if _failures == 0:
		print("\n=== Todos los tests de mallas de bloques de fuerza pasaron ✅ ===\n")
		quit(0)
	else:
		printerr("\n❌ %d TEST(S) FALLARON\n" % _failures)
		quit(1)

func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_failures += 1
	printerr("   ❌ " + message)
	return false

# ─── 1. Los 20 tipos producen malla ────────────────────────────────────────
func _test_all_types_have_mesh() -> void:
	print("\n[1] Verificando que los 20 tipos (380..399) devuelven malla...")
	for t in FORCE_TYPES:
		var node: Node3D = ForceBlocksMeshes.create_visual(t, CELL)
		if not _check(node != null, "create_visual(%d) devolvió null" % t):
			continue
		var meshes := _count_meshes(node)
		print("   tipo %d hijos=%d mesh=%d" % [t, node.get_child_count(), meshes.size()])
		_check(meshes.size() >= 1, "tipo %d no tiene ningún MeshInstance3D" % t)
		for mi in meshes:
			_check((mi as MeshInstance3D).mesh != null, "tipo %d tiene un MeshInstance3D sin mesh" % t)
		node.free()

# ─── 2. Fuera de rango ─────────────────────────────────────────────────────
func _test_out_of_range_returns_null() -> void:
	print("\n[2] Verificando que tipos fuera de rango devuelven null...")
	for t in [0, 9, 26, 100, 377, 379, 403, 500, -1]:
		var node: Node3D = ForceBlocksMeshes.create_visual(t, CELL)
		_check(node == null, "create_visual(%d) debía devolver null" % t)
		if node != null:
			node.free()
	# owns() debe coincidir con el rango declarado
	_check(ForceBlocksMeshes.owns(380), "owns(380) debía ser true")
	_check(ForceBlocksMeshes.owns(402), "owns(402) debía ser true")
	_check(not ForceBlocksMeshes.owns(379), "owns(379) debía ser false")
	_check(not ForceBlocksMeshes.owns(403), "owns(403) debía ser false")

# ─── 3. Geometrías distintas ───────────────────────────────────────────────
func _test_types_are_distinct() -> void:
	print("\n[3] Verificando que tipos distintos producen geometría distinta...")
	# Firma = conteo de hijos + tamaño AABB redondeado + materiales usados.
	var signatures: Dictionary = {}
	for t in FORCE_TYPES:
		var node: Node3D = ForceBlocksMeshes.create_visual(t, CELL)
		if node == null:
			_check(false, "create_visual(%d) devolvió null en el test de unicidad" % t)
			continue
		var sig: String = _signature(node)
		signatures[t] = sig
		node.free()

	# Mismo rol => no puede ser clon exacto salvo que difiera el material.
	for i in FORCE_TYPES.size():
		for j in range(i + 1, FORCE_TYPES.size()):
			var a: int = FORCE_TYPES[i]
			var b: int = FORCE_TYPES[j]
			if signatures.has(a) and signatures.has(b) and signatures[a] == signatures[b]:
				_failures += 1
				printerr("   ❌ Tipos %d y %d son geométrica y materialmente idénticos: %s" % [a, b, signatures[a]])

	# Distintos roles deben diferir de forma manifiesta: comparamos tamaños AABB.
	var aabbs: Dictionary = {}
	for t in FORCE_TYPES:
		var node: Node3D = ForceBlocksMeshes.create_visual(t, CELL)
		if node != null:
			aabbs[t] = _total_aabb_size(node)
			node.free()

	var unique_aabb: int = 0
	var seen: Dictionary = {}
	for t in aabbs:
		var key: String = _round_vec(aabbs[t])
		if not seen.has(key):
			seen[key] = true
			unique_aabb += 1
	print("   firmas de geometría únicas: %d / %d" % [signatures.size(), FORCE_TYPES.size()])
	print("   tamaños AABB únicos: %d / %d" % [unique_aabb, FORCE_TYPES.size()])

# ─── 4. Regresión del factory ──────────────────────────────────────────────
func _test_factory_regression() -> void:
	print("\n[4] Regresión: create_visual_node() con piezas existentes...")
	var cases: Array[int] = [9, 26, 380, 385, 388, 397]
	for t in cases:
		var config: PartConfig = PartConfig.make(t, Vector3i.ZERO, 0, 0, 3)
		var node: Node3D = PartMeshFactory.create_visual_node(config, CELL)
		if not _check(node != null, "create_visual_node(%d) devolvió null" % t):
			continue
		var meshes := _count_meshes(node)
		print("   tipo %d -> %s hijos=%d mesh=%d" % [t, node.name, node.get_child_count(), meshes.size()])
		_check(meshes.size() >= 1, "create_visual_node(%d) no contiene MeshInstance3D" % t)
		node.free()

	# Un bloque de fuerza no debe usar el bloque azul básico por accidente:
	# su nombre de raíz debe provenir de la malla propia, no de "ChassisBlock".
	var fb_config: PartConfig = PartConfig.make(380, Vector3i.ZERO, 0, 0, 3)
	var fb_node: Node3D = PartMeshFactory.create_visual_node(fb_config, CELL)
	if fb_node != null:
		var first_name: String = fb_node.get_child(0).name if fb_node.get_child_count() > 0 else ""
		print("   tipo 380 primer hijo: %s" % first_name)
		_check(first_name != "ChassisBlock", "tipo 380 sigue renderizando el bloque de chasis")
		fb_node.free()

# ─── Helpers ───────────────────────────────────────────────────────────────
func _count_meshes(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is MeshInstance3D:
			out.append(child)
		elif child is Node3D:
			out.append_array(_count_meshes(child))
	return out

func _total_aabb_size(node: Node3D) -> Vector3:
	var mins := Vector3(INF, INF, INF)
	var maxs := Vector3(-INF, -INF, -INF)
	var found: bool = false
	for child in node.get_children():
		if child is MeshInstance3D and child.mesh != null:
			var xf: Transform3D = (child as MeshInstance3D).transform
			var aabb: AABB = (child as MeshInstance3D).mesh.get_aabb()
			for i in 8:
				var p: Vector3 = xf * aabb.get_endpoint(i)
				mins = Vector3(minf(mins.x, p.x), minf(mins.y, p.y), minf(mins.z, p.z))
				maxs = Vector3(maxf(maxs.x, p.x), maxf(maxs.y, p.y), maxf(maxs.z, p.z))
				found = true
		elif child is Node3D:
			var sub: Vector3 = _total_aabb_size(child)
			if sub != Vector3.ZERO:
				maxs = Vector3(maxf(maxs.x, sub.x), maxf(maxs.y, sub.y), maxf(maxs.z, sub.z))
				mins = Vector3(minf(mins.x, 0.0), minf(mins.y, 0.0), minf(mins.z, 0.0))
				found = true
	if not found:
		return Vector3.ZERO
	return maxs - mins

func _signature(node: Node3D) -> String:
	var meshes := _count_meshes(node)
	var mats: Array = []
	for mi in meshes:
		var m: Material = (mi as MeshInstance3D).material_override
		mats.append(str(m.get_instance_id()) if m != null else "none")
	mats.sort()
	return "children=%d|aabb=%s|mats=%s" % [
		node.get_child_count(),
		_round_vec(_total_aabb_size(node)),
		",".join(mats),
	]

func _round_vec(v: Vector3) -> String:
	return "%.2f,%.2f,%.2f" % [v.x, v.y, v.z]
