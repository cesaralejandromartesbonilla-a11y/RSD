## gears_analyzer.gd
## Reglas de engranado entre piezas de tipo engranaje.
## Traducción del algoritmo de GearsAnalyzer de Screw Drivers con soporte para:
## 1. Engranajes rectos coplanares / paralelos (mismo eje).
## 2. Engranajes cónicos / bevel a 90 grados (ejes perpendiculares, ej: longitudinal Z a lateral X).

class_name GearsAnalyzer
extends RefCounted

const PartData = preload("res://core/part_data.gd")

## Retorna true si gear1 y gear2 pueden engranar entre sí.
## También indica si giran en sentidos opuestos (siempre true en engranaje directo).
static func can_mesh(gear1: PartConfig, gear2: PartConfig) -> bool:
	var _opposite := false
	return _check_mesh(gear1, gear2, _opposite)

static func can_mesh_with_direction(gear1: PartConfig, gear2: PartConfig,
		turns_opposite: Array) -> bool:
	turns_opposite.clear()
	turns_opposite.append(false)
	var result := _check_mesh(gear1, gear2, turns_opposite[0])
	turns_opposite[0] = true  # siempre opuesto en engranaje directo
	return result

## Retorna todos los PartConfig del grafo que engranan con gear.
static func find_meshing(gear: PartConfig, all_parts: Array[PartConfig]) -> Array[PartConfig]:
	var result: Array[PartConfig] = []
	for other in all_parts:
		if other.equals(gear):
			continue
		if not PartData.is_gear(other.part_type):
			continue
		if can_mesh(gear, other):
			result.append(other)
	return result

# ─── Reglas geométricas (de Screw Drivers, observadas por ILSpy) ───────────
# Distancia discreta entre centros en celdas de grid = (r1 + r2) / 2
# radio: GEAR_8=1 (8T), GEAR_16=2 (16T), GEAR_24=3 (24T), GEAR_32=4 (32T), GEAR_40=5 (40T)
#
# Tabla exacta de distancias en grid (Screw Drivers ILSpy):
#   Gear8  ↔ Gear8:  (1 + 1)/2 = 1 celda  (tocándose en celdas adyacentes)
#   Gear8  ↔ Gear24: (1 + 3)/2 = 2 celdas (1 celda de separación entre centros)
#   Gear8  ↔ Gear40: (1 + 5)/2 = 3 celdas
#   Gear24 ↔ Gear24: (3 + 3)/2 = 3 celdas
#   Gear24 ↔ Gear40: (3 + 5)/2 = 4 celdas
#   Gear40 ↔ Gear40: (5 + 5)/2 = 5 celdas

static func get_mesh_distance(part_type1: int, part_type2: int) -> int:
	var r1 := PartData.get_gear_radius(part_type1)
	var r2 := PartData.get_gear_radius(part_type2)
	if r1 == 0 or r2 == 0:
		return 0
	if (r1 + r2) % 2 != 0:
		return 0
	return ((r1 + r2) / 2) * PartData.SUBDIVISIONS

static func _check_mesh(g1: PartConfig, g2: PartConfig, _out_opposite: bool) -> bool:
	# Caso A: Ejes paralelos (mismo eje o eje opuesto) -> Engranajes rectos
	if _same_axis(g1.direction, g2.direction):
		var expected_dist: int = get_mesh_distance(g1.part_type, g2.part_type)
		if expected_dist == 0:
			return false

		# El vector desde g1 a g2 NO debe estar a lo largo del eje de la dirección
		var dir_vec: Vector3 = _direction_to_vec(g1.direction)
		var delta_i: Vector3i = g2.position - g1.position
		var delta: Vector3 = Vector3(delta_i)

		# delta en la dirección del eje propio no debe ser el dominante
		var along_axis: float = abs(delta.dot(dir_vec))
		if along_axis > 0.1:
			return false  # uno está DETRÁS del otro, no al lado

		# La distancia perpendicular al eje debe ser exactamente expected_dist
		var perp_dist: int = _perp_distance(delta, dir_vec)
		return perp_dist == expected_dist

	# Caso B: Ejes perpendiculares (90 grados) -> Engranajes cónicos / bevel / a 90°
	elif _is_perpendicular(g1.direction, g2.direction):
		var v1: Vector3 = _direction_to_vec(g1.direction)
		var v2: Vector3 = _direction_to_vec(g2.direction)
		var v3: Vector3 = v1.cross(v2).normalized()

		var delta_i: Vector3i = g2.position - g1.position
		var delta: Vector3 = Vector3(delta_i)

		# 1. Deben estar alineados en el tercer eje (v3)
		var along_v3: float = absf(delta.dot(v3))
		if along_v3 > 0.5:
			return false  # Niveles distintos en el eje perpendicular

		# 2. Desplazamiento en el plano (v1, v2)
		var dist_axis1: int = int(round(absf(delta.dot(v2))))
		var dist_axis2: int = int(round(absf(delta.dot(v1))))

		if dist_axis1 == 0 and dist_axis2 == 0:
			return false

		var r1 := PartData.get_gear_radius(g1.part_type)
		var r2 := PartData.get_gear_radius(g2.part_type)
		if r1 == 0 or r2 == 0:
			return false

		# Ningún engranaje a 90° puede engranar más allá del alcance físico de su radio (+ tolerancia de 1 micro-voxel)
		# Esto erradica el torque 'a bluetooth' en engranajes pequeños separados en el espacio
		if dist_axis1 > (r1 + 1) or dist_axis2 > (r2 + 1):
			return false

		# Verificación de acoplamiento coplanar de dientes a 90°:
		# Caso 1: Contacto en esquina de paso (miter / bevel gear pair)
		# dist_axis1 (desplazamiento a lo largo de v2) debe alcanzar el radio r1 del engranaje 1
		# dist_axis2 (desplazamiento a lo largo de v1) debe alcanzar el radio r2 del engranaje 2
		var corner_mesh: bool = absi(dist_axis1 - r1) <= 1 and absi(dist_axis2 - r2) <= 1

		# Caso 2: Contacto frontal / corona / intersección perpendicular (crown gear)
		# Un eje pasa alineado o rasante al plano del engranaje y el otro conecta en su radio exterior
		var crown_mesh_1: bool = dist_axis1 <= 1 and absi(dist_axis2 - r2) <= 1
		var crown_mesh_2: bool = dist_axis2 <= 1 and absi(dist_axis1 - r1) <= 1

		return corner_mesh or crown_mesh_1 or crown_mesh_2

	return false

static func _is_perpendicular(d1: int, d2: int) -> bool:
	var v1 := _direction_to_vec(d1)
	var v2 := _direction_to_vec(d2)
	return is_zero_approx(v1.dot(v2))

static func _same_axis(d1: int, d2: int) -> bool:
	## North↔South, East↔West, Up↔Down son el mismo eje.
	return d1 == d2 or _opposite_direction(d1) == d2

static func _opposite_direction(d: int) -> int:
	match d:
		0: return 2  # NORTH → SOUTH
		2: return 0  # SOUTH → NORTH
		1: return 3  # EAST  → WEST
		3: return 1  # WEST  → EAST
		4: return 5  # UP    → DOWN
		5: return 4  # DOWN  → UP
	return d

static func _direction_to_vec(d: int) -> Vector3:
	match d:
		0: return Vector3(0, 0, 1)   # NORTH = +Z
		2: return Vector3(0, 0, -1)  # SOUTH = -Z
		1: return Vector3(1, 0, 0)   # EAST  = +X
		3: return Vector3(-1, 0, 0)  # WEST  = -X
		4: return Vector3(0, 1, 0)   # UP    = +Y
		5: return Vector3(0, -1, 0)  # DOWN  = -Y
	return Vector3.ZERO

static func _perp_distance(delta: Vector3, axis: Vector3) -> int:
	## Distancia de delta proyectada en el plano perpendicular al eje.
	var projected: Vector3 = delta - axis * delta.dot(axis)
	return int(round(projected.length()))
