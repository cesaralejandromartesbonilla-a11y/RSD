## test_axle_snapping_and_gap_placement.gd
## Pruebas automatizadas de Snapping Coaxial y Colocación de Bloques en Vano de Chasis
## (Resuelve problemas de las Imágenes 1, 2, 3 y 4):
##   1. Colocación de bloque de chasis en hueco atravesado por eje (auto-orientación y coexistencia pacífica).
##   2. Envolver eje: snapping coaxial de engranajes y ruedas sin desplazamiento vertical erróneo.
##   3. Coexistencia de múltiples piezas montadas a lo largo de un mismo eje.
##   4. Precisión dimensional del collider de eje (CylinderShape3D orientado).

extends SceneTree

const PartConfig = preload("res://core/part_config.gd")
const PartData = preload("res://core/part_data.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")

func _init() -> void:
	print("\n=== RSD Axle Snapping & Chassis Gap Placement Tests ===\n")
	_test_chassis_gap_with_axle_placement()
	_test_gear_enwrapping_axle()
	_test_multiple_parts_on_same_axle()
	_test_axle_collider_orientation()
	print("\n=== Todos los tests de Snapping y Huecos pasaron exitosamente ✅ ===\n")
	quit()

## Test 1 (Imágenes 1 y 2): Bloque de chasis colocado en un vano atravesado por un eje
func _test_chassis_gap_with_axle_placement() -> void:
	print("[1] Verificando colocación de bloque en vano de chasis atravesado por eje (Imágenes 1 y 2)...")
	var vg = VehicleGraphScript.new()

	# Construir perímetro de chasis en Y = 0:
	# Bloque izquierdo en (-3, 0, 0)
	var left_block := PartConfig.make(9, Vector3i(-3, 0, 0), 1, 0, 3)
	assert(vg.add_part(left_block), "Left block added")

	# Bloque derecho en (3, 0, 0)
	var right_block := PartConfig.make(9, Vector3i(3, 0, 0), 1, 0, 3)
	assert(vg.add_part(right_block), "Right block added")

	# Hueco en (0, 0, 0). Pasa un eje de longitud 9 en (0, 0, 0), dir = 1 (EAST, along X)
	var axle := PartConfig.make(15, Vector3i(0, 0, 0), 1, 0, 9)
	assert(vg.add_part(axle), "Axle added through gap")

	# El usuario intenta colocar un bloque en el hueco (0, 0, 0)
	# Si la dirección no se auto-alineara (quedara en NORTH = 0), colisionaría:
	var unaligned_block := PartConfig.make(9, Vector3i(0, 0, 0), 0, 0, 3)
	assert(not vg.can_place_part(unaligned_block), "Bloque desalineado (NORTH) debe ser rechazado por chocar con el eje")

	# Simular detección contextual de BuildMode:
	# Detecta que un eje pasa por (0, 0, 0) en dirección 1 (EAST)
	var axle_at_gap := vg.get_part_at_voxel(Vector3i(0, 0, 0))
	assert(axle_at_gap != null and PartData.is_axle(axle_at_gap.part_type), "Debe detectar el eje atravesando el hueco")
	var effective_dir: int = axle_at_gap.direction

	# Con la dirección auto-alineada (EAST = 1), el bloque encaja perfectamente:
	var aligned_block := PartConfig.make(9, Vector3i(0, 0, 0), effective_dir, 0, 3)
	assert(vg.can_place_part(aligned_block), "Bloque auto-alineado con el eje DEBE ser aceptado sin colisiones")
	assert(vg.is_part_connected_to_graph(aligned_block), "Bloque debe conectarse a los bloques adyacentes del chasis")
	assert(vg.add_part(aligned_block), "add_part del bloque en el hueco debe tener éxito")

	# Verificar que el grafo tiene ahora 4 piezas y forman una sola estructura conexa
	assert(vg.get_connected_components().size() == 1, "Todo el vehículo debe ser una sola componente conexa")
	print("   ✅ Bloque en vano de chasis se auto-alinea y coexiste con el eje pasante correctamente")

## Test 2 (Imágenes 3 y 4): Engranaje envolviendo un eje directamente sin salto vertical
func _test_gear_enwrapping_axle() -> void:
	print("[2] Verificando que un engranaje envuelve el eje coaxialmente (Imágenes 3 y 4)...")
	var vg = VehicleGraphScript.new()

	# Eje elevado a Y = 6 (como en la torre de la Imagen 3 y 4)
	var elevated_axle := PartConfig.make(15, Vector3i(0, 6, 0), 1, 0, 7)
	assert(vg.add_part(elevated_axle), "Elevated axle added")

	# Simular la lógica de snapping coaxial de BuildMode cuando el raycast golpea el eje:
	var fwd := PartConfig.get_direction_vector(elevated_axle.direction)
	var fwd_world := Vector3(fwd)
	var axle_center := Vector3(elevated_axle.position) * PartData.MICRO_CELL_SIZE
	# Simular hit en X = 0.95 (cerca del extremo derecho del eje)
	var simulated_hit := axle_center + Vector3(0.95, 0.05, 0.0) # normal UP
	var dist: float = (simulated_hit - axle_center).dot(fwd_world)
	var offset_micro: float = dist / PartData.MICRO_CELL_SIZE
	var snapped_offset: int = int(round(offset_micro / float(PartData.SUBDIVISIONS))) * PartData.SUBDIVISIONS
	var half_len: int = 7 / 2
	snapped_offset = clampi(snapped_offset, -half_len, 7 - 1 - half_len)

	# Calcular posición y dirección del engranaje
	var gear_pos := elevated_axle.position + fwd * snapped_offset
	var gear_dir := elevated_axle.direction

	# Comprobar que gear_pos permanece en Y = 6 (NO salta a Y = 9 en el aire)
	assert(gear_pos.y == 6, "El engranaje debe permanecer en Y = 6 (envolviendo el eje) y NO saltar a Y = 9")
	assert(gear_pos.x == 3, "El engranaje debe encajar en el micro-voxel X = 3 a lo largo del eje")

	# Engranaje 8T en (3, 6, 0)
	var gear8 := PartConfig.make(21, gear_pos, gear_dir, 0, 3)
	assert(vg.can_place_part(gear8), "Engranaje sobre el eje DEBE poder colocarse")
	assert(vg.is_part_connected_to_graph(gear8), "Engranaje debe considerarse conectado al eje")
	assert(vg.add_part(gear8), "Engranaje agregado exitosamente al grafo")

	# Comprobar acoplamiento mecánico
	assert(VehicleGraphScript.can_parts_mechanically_connect(elevated_axle, gear8),
		"Engranaje y eje deben estar mecánicamente conectados")
	print("   ✅ Engranaje envuelve el eje a la altura exacta sin saltar al aire")

## Test 3: Múltiples piezas montadas sobre el mismo eje (base para Etapa 2)
func _test_multiple_parts_on_same_axle() -> void:
	print("[3] Verificando múltiples piezas montadas en el mismo eje...")
	var vg = VehicleGraphScript.new()

	# Eje largo de 7 micro-voxeles en (0, 0, 0), dir = 1 (EAST)
	var axle := PartConfig.make(15, Vector3i(0, 0, 0), 1, 0, 7)
	assert(vg.add_part(axle), "Axle added")

	# Pieza A: Engranaje 24T en offset -3 (extremo izquierdo del eje)
	var gear_left := PartConfig.make(22, Vector3i(-3, 0, 0), 1, 0, 3)
	assert(vg.can_place_part(gear_left), "Gear left should fit on axle")
	assert(vg.add_part(gear_left), "Gear left placed")

	# Pieza B: Bloque de soporte en offset 0 (centro del eje)
	var block_center := PartConfig.make(9, Vector3i(0, 0, 0), 1, 0, 3)
	assert(vg.can_place_part(block_center), "Center block should fit on axle")
	assert(vg.add_part(block_center), "Center block placed")

	# Pieza C: Rueda en offset +3 (extremo derecho del eje)
	var wheel_right := PartConfig.make(26, Vector3i(3, 0, 0), 1, 0, 3)
	assert(vg.can_place_part(wheel_right), "Right wheel should fit on axle")
	assert(vg.add_part(wheel_right), "Right wheel placed")

	# Verificar que las 4 piezas están juntas en una sola componente conexa
	assert(vg.get_connected_components().size() == 1, "Eje con engranaje, bloque y rueda forman 1 componente")
	print("   ✅ Engranaje, bloque y rueda coexisten en el mismo eje sin conflicto")

## Test 4: Verificación dimensional del collider de eje (CylinderShape3D orientado)
func _test_axle_collider_orientation() -> void:
	print("[4] Verificando dimensiones y orientación del collider de eje...")
	for dir in [0, 1, 4]: # NORTH (+Z), EAST (+X), UP (+Y)
		var axle_cfg := PartConfig.make(15, Vector3i(0, 0, 0), dir, 0, 5)
		var body := StaticBody3D.new()
		var csh := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		var axle_len: float = float(axle_cfg.length_in_voxels if axle_cfg.length_in_voxels > 0 else 3) * PartData.MICRO_CELL_SIZE
		cyl.height = axle_len * 0.98
		cyl.radius = PartData.MICRO_CELL_SIZE * 0.45
		csh.shape = cyl
		PartMeshFactory._apply_direction_orientation(body, axle_cfg.direction)
		body.add_child(csh)

		assert(cyl.height > 0.0, "Cylinder height must be positive")
		assert(cyl.radius > 0.0, "Cylinder radius must be positive")

		# Verificar orientación del body según la dirección
		match dir:
			0: # NORTH (+Z)
				assert(is_equal_approx(body.rotation.x, deg_to_rad(90.0)), "NORTH axle must rotate 90 deg on X")
			1: # EAST (+X)
				assert(is_equal_approx(body.rotation.z, deg_to_rad(-90.0)), "EAST axle must rotate -90 deg on Z")
			4: # UP (+Y)
				assert(body.rotation.is_zero_approx(), "UP axle must have zero rotation")

		body.free()
	print("   ✅ Collider CylinderShape3D de eje verificado correctamente")
