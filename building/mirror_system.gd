## mirror_system.gd
## Sistema modular de Simetría Bilateral (Modo Espejo) para RSD.
## Implementa la simetría sobre el plano longitudinal X = 0 (Sección QoL del taller).
##
## Características:
##   - Reflexión matemática exacta de coordenadas espaciales: X -> -X
##   - Reflexión de vectores de dirección: EAST (1) <-> WEST (3), NORTH/SOUTH/UP/DOWN invariantes
##   - Reflexión de rotación axial (roll): rot' = (4 - rot) % 4
##   - Detección de piezas en línea central (X = 0) para prevenir duplicación sobre sí mismas
##   - Ajuste automático de offset para piezas volumétricas asimétricas (planchas 2x2, vigas L)

class_name MirrorSystem
extends RefCounted

const PartConfigScript = preload("res://core/part_config.gd")

## Devuelve la dirección reflejada en el plano YZ (inversión en X).
static func get_mirrored_direction(dir: int) -> int:
	match dir:
		1: return 3  # EAST -> WEST
		3: return 1  # WEST -> EAST
		_: return dir # NORTH, SOUTH, UP, DOWN no cambian en X

## Devuelve la rotación axial (roll) reflejada en el plano YZ.
static func get_mirrored_rotation(rot: int) -> int:
	return (4 - (rot % 4)) % 4

## Genera la configuración de pieza homóloga reflejada para Modo Espejo.
static func get_mirrored_config(cfg: PartConfig) -> PartConfig:
	if cfg == null:
		return null

	var m_dir: int = get_mirrored_direction(cfg.direction)
	var m_rot: int = get_mirrored_rotation(cfg.rotation)
	var m_pos := Vector3i(-cfg.position.x, cfg.position.y, cfg.position.z)

	var m_cfg := PartConfig.make(cfg.part_type, m_pos, m_dir, m_rot, cfg.length_in_voxels)

	# Verificar si los micro-voxeles ocupados coinciden exactamente con la inversión en X
	var orig_voxels: Array[Vector3i] = cfg.get_occupied_voxels()
	if orig_voxels.is_empty():
		return m_cfg

	var target_voxels: Array[Vector3i] = []
	for v in orig_voxels:
		target_voxels.append(Vector3i(-v.x, v.y, v.z))

	var m_voxels: Array[Vector3i] = m_cfg.get_occupied_voxels()
	target_voxels.sort()
	m_voxels.sort()

	# Si difieren por desplazamiento del origen local en piezas asimétricas (ej. 2x2):
	if target_voxels != m_voxels:
		var sum_t := Vector3i.ZERO
		for v in target_voxels:
			sum_t += v
		var sum_m := Vector3i.ZERO
		for v in m_voxels:
			sum_m += v
		var diff := (sum_t - sum_m) / orig_voxels.size()
		m_pos += diff
		m_cfg = PartConfig.make(cfg.part_type, m_pos, m_dir, m_rot, cfg.length_in_voxels)

	return m_cfg

## Determina si una pieza está ubicada exactamente en la línea central (plano X = 0)
## de modo que su versión reflejada ocuparía exactamente los mismos micro-voxeles.
static func is_centerline_piece(cfg: PartConfig) -> bool:
	if cfg == null:
		return false
	var voxels: Array[Vector3i] = cfg.get_occupied_voxels()
	if voxels.is_empty():
		return cfg.position.x == 0

	var orig_set: Array[Vector3i] = voxels.duplicate()
	var target_set: Array[Vector3i] = []
	for v in voxels:
		target_set.append(Vector3i(-v.x, v.y, v.z))

	orig_set.sort()
	target_set.sort()
	return orig_set == target_set
