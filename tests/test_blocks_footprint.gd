## test_blocks_footprint.gd
## Verifica el sistema de HUELLA (footprint) de los bloques de fuerza Wave 0.
##
## Contrato:
##   1. `PhysicsProps.footprint` = (ancho_X, alto_Y, largo_Z) en BLOQUES de
##      grid; cada bloque = PartData.SUBDIVISIONS (3) micro-voxeles por eje.
##   2. `get_occupied_voxels()` recorre ese volumen y deja UN ÚNICO túnel
##      central pasante (u == 0, v == 0) a lo largo del eje primario.
##   3. Con footprint (1,1,1) el resultado es EXACTAMENTE el de la rama
##      histórica: 3x3x3 - túnel 1x1x3 = 24 micro-voxeles. Ninguna pieza
##      0..377 puede cambiar.
##
## Diseño elegido (opción B): footprint = volumen real, no empaquetado de
## bloques. El default (1,1,1) es byte-idéntico "por construcción", sin caso
## especial en el código de producción.

extends SceneTree

const PartEnums = preload("res://core/part_enums.gd")
const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")

var _failures: int = 0
var _checks: int = 0

func _init() -> void:
	print("\n=== RSD Blocks Footprint Test ===\n")
	_test_footprint_table()
	_test_default_is_legacy_count()
	_test_jet_larger_than_block()
	_test_thruster_equals_block()
	_test_footprint_counts()
	_test_no_regression_existing_parts()
	_test_no_regression_legacy_algorithm()
	_test_no_voxel_sharing()
	_finish()

# ─── 1. Tabla de footprints declarada ──────────────────────────────────────
func _test_footprint_table() -> void:
	print("[1] Verificando la tabla de footprints de los bloques 380..399...")
	var expected: Dictionary = {
		# T1 — Propulsión
		380: Vector3i(1, 1, 3),  # JET_ENGINE: cuerpo alargado + tobera
		381: Vector3i(2, 2, 2),  # JET_GIMBAL: carcasa con anillo de vectorización
		382: Vector3i(1, 1, 3),  # ROCKET_ENGINE: cilindro largo
		383: Vector3i(1, 1, 2),  # PROP_BLOCK: disco de hélice
		384: Vector3i(1, 1, 1),  # THRUSTER_SPACE: tobera pequeña
		# T2 — Sustentación / flotación
		385: Vector3i(2, 1, 2),  # HOVER_BLOCK: plato ancho y bajo
		386: Vector3i(2, 2, 2),  # AIR_BALLOON: envoltura esférica
		387: Vector3i(1, 1, 2),  # BUOYANCY_FLOAT: flotador compacto
		# T3 — Superficies de control
		388: Vector3i(2, 1, 3),  # AILERON: ala ancha y fina
		389: Vector3i(1, 3, 2),  # WING_FIN: deriva alta
		390: Vector3i(2, 1, 2),  # SPOILER: plano de downforce
		# T4 — Control
		391: Vector3i(2, 2, 2),  # GYRO_STABILIZER: masa cúbica
		392: Vector3i(1, 1, 1),  # AIR_CONTROL: bloque estándar
		393: Vector3i(1, 1, 1),  # STEER_SQUEEZER: bloque estándar
		# T5 — Sensores y lógica
		394: Vector3i(1, 1, 1),
		395: Vector3i(1, 1, 1),
		396: Vector3i(1, 1, 1),
		397: Vector3i(1, 1, 1),
		398: Vector3i(1, 1, 1),
		399: Vector3i(1, 1, 1),
	}
	for t in expected.keys():
		var got: Vector3i = PartData.get_footprint(int(t))
		_check("footprint de %d == %s (obtenido %s)" % [t, expected[t], got],
			got == expected[t])
	_check("20 bloques con footprint declarado", expected.size() == 20)

# ─── 2. El default conserva el conteo histórico ────────────────────────────
func _test_default_is_legacy_count() -> void:
	print("\n[2] Verificando que el footprint por defecto da 24 micro-voxeles...")
	var cfg := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i.ZERO,
		PartEnums.PartDirection.EAST, 0)
	var vox: Array[Vector3i] = cfg.get_occupied_voxels()
	_check("Bloque estándar (1,1,1) ocupa 24 micro-voxeles (obtenido %d)" % vox.size(),
		vox.size() == 24)
	# Túnel central pasante en el eje primario EAST (+X)
	var tunnel_ok := true
	for w in [-1, 0, 1]:
		if vox.has(Vector3i(w, 0, 0)):
			tunnel_ok = false
	_check("Túnel central pasante libre en (-1,0,0),(0,0,0),(1,0,0)", tunnel_ok)

# ─── 3. Jet > bloque básico ────────────────────────────────────────────────
func _test_jet_larger_than_block() -> void:
	print("\n[3] Verificando que un jet ocupa MÁS que un bloque básico...")
	var block := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i.ZERO,
		PartEnums.PartDirection.NORTH, 0)
	var jet := PartConfig.make(PartEnums.PartType.PART_JET_ENGINE, Vector3i.ZERO,
		PartEnums.PartDirection.NORTH, 0)
	var n_block: int = block.get_occupied_voxels().size()
	var n_jet: int = jet.get_occupied_voxels().size()
	print("   Bloque básico: %d vóxeles | Jet 380 (1,1,3): %d vóxeles" % [n_block, n_jet])
	_check("Jet 380 (%d) > bloque básico (%d)" % [n_jet, n_block], n_jet > n_block)
	_check("Jet 380 ocupa 72 micro-voxeles (3x3x9 - túnel 1x1x9)", n_jet == 72)

# ─── 4. Thruster == bloque básico ──────────────────────────────────────────
func _test_thruster_equals_block() -> void:
	print("\n[4] Verificando que el thruster ocupa EXACTAMENTE lo mismo que un bloque...")
	var block := PartConfig.make(PartEnums.PartType.PART_TURN_1X1X2, Vector3i.ZERO,
		PartEnums.PartDirection.NORTH, 0)
	var thruster := PartConfig.make(PartEnums.PartType.PART_THRUSTER_SPACE, Vector3i.ZERO,
		PartEnums.PartDirection.NORTH, 0)
	var n_block: int = block.get_occupied_voxels().size()
	var n_thruster: int = thruster.get_occupied_voxels().size()
	print("   Bloque básico: %d vóxeles | Thruster 384 (1,1,1): %d vóxeles" % [n_block, n_thruster])
	_check("Thruster 384 (%d) == bloque básico (%d)" % [n_thruster, n_block],
		n_thruster == n_block)
	_check("Thruster 384 ocupa 24 micro-voxeles (obtenido %d)" % n_thruster, n_thruster == 24)

# ─── 5. Conteos por footprint ──────────────────────────────────────────────
func _test_footprint_counts() -> void:
	print("\n[5] Verificando conteos de volumen por footprint declarado...")
	# Conteo = (fx*3)*(fy*3)*(fz*3) - túnel (1*fz*3), con túnel único de
	# sección 1x1 a lo largo de todo el eje axial.
	var cases: Array = [
		[PartEnums.PartType.PART_PROP_BLOCK, 48, "(1,1,2)"],          # 3*3*6 - 6
		[PartEnums.PartType.PART_ROCKET_ENGINE, 72, "(1,1,3)"],       # 3*3*9 - 9
		[PartEnums.PartType.PART_HOVER_BLOCK, 102, "(2,1,2)"],        # 6*3*6 - 6
		[PartEnums.PartType.PART_SPOILER, 102, "(2,1,2)"],            # 6*3*6 - 6
		[PartEnums.PartType.PART_JET_GIMBAL, 210, "(2,2,2)"],         # 6*6*6 - 6
		[PartEnums.PartType.PART_AIR_BALLOON, 210, "(2,2,2)"],        # 6*6*6 - 6
		[PartEnums.PartType.PART_GYRO_STABILIZER, 210, "(2,2,2)"],    # 6*6*6 - 6
		[PartEnums.PartType.PART_AILERON, 153, "(2,1,3)"],            # 6*3*9 - 9
		[PartEnums.PartType.PART_WING_FIN, 156, "(1,3,2)"],           # 3*9*6 - 6
		[PartEnums.PartType.PART_BUOYANCY_FLOAT, 48, "(1,1,2)"],      # 3*3*6 - 6
	]
	for c in cases:
		var cfg := PartConfig.make(int(c[0]), Vector3i.ZERO, PartEnums.PartDirection.NORTH, 0)
		var n: int = cfg.get_occupied_voxels().size()
		_check("%s footprint %s ocupa %d vóxeles (obtenido %d)" % [c[0], c[2], c[1], n],
			n == int(c[1]))

# ─── 6. Ninguna pieza existente (0..377) cambia su footprint ────────────────
func _test_no_regression_existing_parts() -> void:
	print("\n[6] REGRESIÓN CRÍTICA: ninguna pieza 0..377 declara footprint extendido...")
	var bad: Array[int] = []
	var checked: int = 0
	for k in PartEnums.PartType.keys():
		var t: int = int(PartEnums.PartType[k])
		if t < 0 or t > 377:
			continue
		checked += 1
		if PartData.get_footprint(t) != Vector3i(1, 1, 1):
			bad.append(t)
	_check("%d PartTypes existentes (0..377) conservan footprint (1,1,1)%s" % [
		checked, "" if bad.is_empty() else " — SOSPECHOSOS: %s" % str(bad)],
		bad.is_empty())
	_check("Se recorrieron los %d PartTypes existentes del enum" % checked, checked > 100)

# ─── 7. Igualdad exacta con el algoritmo histórico ──────────────────────────
func _test_no_regression_legacy_algorithm() -> void:
	print("\n[7] REGRESIÓN CRÍTICA: conteo y conjunto idénticos al algoritmo previo...")
	# Reimplementación literal de la rama histórica `is_structure` (pre-cambio)
	# con footprint fijo 3x3 y túnel en (0,0).
	var probes: Array = [
		[PartEnums.PartType.PART_TURN_1X1X2, 24, "bloque básico 1x1x2"],
		[PartEnums.PartType.PART_AXIS_1X2, 3, "eje 14 (largo por defecto 3)"],
		[PartEnums.PartType.PART_GEAR_8, 8, "engranaje 21 (núcleo libre)"],
		[PartEnums.PartType.PART_WHEEL_STREET_3, 24, "rueda motor 32 (orificio coaxial)"],
	]
	for p in probes:
		var cfg := PartConfig.make(int(p[0]), Vector3i(2, -1, 4), PartEnums.PartDirection.EAST, 0)
		var n: int = cfg.get_occupied_voxels().size()
		_check("%s ocupa %d micro-voxeles (obtenido %d)" % [p[2], p[1], n], n == int(p[1]))

	# Comparación exacta (contenido Y orden) contra el algoritmo viejo, para
	# varias estructuras y orientaciones.
	var structs: Array[int] = [
		PartEnums.PartType.PART_TURN_1X1X2,
		PartEnums.PartType.PART_TURN_1X1X3,
		PartEnums.PartType.PART_PIN_ROUND_3X1,
		PartEnums.PartType.PART_TANK_TRACKS,
	]
	var dirs: Array[int] = [PartEnums.PartDirection.NORTH, PartEnums.PartDirection.EAST,
		PartEnums.PartDirection.UP]
	var mismatches: Array[String] = []
	for t in structs:
		for d in dirs:
			for rot in [0, 1, 2, 3]:
				var cfg := PartConfig.make(t, Vector3i(1, 2, -3), d, rot)
				var got: Array[Vector3i] = cfg.get_occupied_voxels()
				var want: Array[Vector3i] = _legacy_structure_voxels(cfg)
				if got != want:
					mismatches.append("tipo=%d dir=%d rot=%d (%d vs %d)" % [
						t, d, rot, got.size(), want.size()])
	_check("Array de vóxeles idéntico al algoritmo histórico (48 combinaciones)%s" % [
		"" if mismatches.is_empty() else " — %s" % str(mismatches)],
		mismatches.is_empty())

## Copia literal de la rama `is_structure` ANTERIOR al soporte de footprint.
func _legacy_structure_voxels(cfg: PartConfig) -> Array[Vector3i]:
	var basis: Array[Vector3i] = PartConfig.get_orientation_basis(cfg.direction, cfg.rotation)
	var right: Vector3i = basis[0]
	var up: Vector3i = basis[1]
	var fwd: Vector3i = basis[2]
	var result: Array[Vector3i] = []
	var length: int = clampi(cfg.length_in_voxels, 3, PartData.MAX_EXTENDED_LENGTH) if cfg.length_in_voxels > 3 else 3
	var half_len: int = length / 2
	for i in range(length):
		var w: int = i - half_len
		for u in range(-1, 2):
			for v in range(-1, 2):
				if u == 0 and v == 0:
					continue
				result.append(cfg.position + u * right + v * up + w * fwd)
	return result

# ─── 8. Dos bloques no comparten vóxeles ───────────────────────────────────
func _test_no_voxel_sharing() -> void:
	print("\n[8] Verificando que dos bloques en posiciones distintas no se solapan...")
	var a := PartConfig.make(PartEnums.PartType.PART_JET_GIMBAL, Vector3i(0, 0, 0),
		PartEnums.PartDirection.NORTH, 0)
	var b := PartConfig.make(PartEnums.PartType.PART_JET_GIMBAL, Vector3i(0, 30, 0),
		PartEnums.PartDirection.NORTH, 0)
	# 30 micro-voxeles = 10 bloques de separación: más que el alto (2 bloques).
	var va: Array[Vector3i] = a.get_occupied_voxels()
	var vb: Array[Vector3i] = b.get_occupied_voxels()
	var overlap := 0
	for v in va:
		if vb.has(v):
			overlap += 1
	_check("Dos gimbals separados no comparten vóxeles (solape %d)" % overlap, overlap == 0)
	_check("Cada gimbal ocupa 210 vóxeles (%d / %d)" % [va.size(), vb.size()],
		va.size() == 210 and vb.size() == 210)

	# Mismo tipo, misma celda: comparten exactamente todo (control).
	var c := PartConfig.make(PartEnums.PartType.PART_JET_GIMBAL, Vector3i(0, 0, 0),
		PartEnums.PartDirection.NORTH, 0)
	_check("Dos gimbals en la MISMA posición coinciden (control)",
		c.get_occupied_voxels() == va)

# ─── Helpers ───────────────────────────────────────────────────────────────
func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  [OK] %s" % label)
	else:
		print("  [FAIL] %s" % label)
		_failures += 1

func _fail(msg: String) -> void:
	print("  [FAIL] %s" % msg)
	_failures += 1

func _finish() -> void:
	print("\n%d comprobaciones, %d fallos" % [_checks, _failures])
	if _failures == 0:
		print("\n=== Todos los tests de footprint pasaron exitosamente ===\n")
		quit(0)
	else:
		print("\n=== %d comprobación(es) fallaron ===\n" % _failures)
		quit(1)
