## build_tool_logic.gd
## Lógica pura de Extensor/Cincel, ciclos de escalado y offset de grilla.

class_name BuildToolLogic
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")

const GEAR_CYCLE: Array[int] = [21, 306, 22, 307, 83]
const WHEEL_STREET_CYCLE: Array[int] = [26, 31, 32, 33]
const WHEEL_DIRT_CYCLE: Array[int] = [134, 49, 135]
const WHEEL_RACING_CYCLE: Array[int] = [313, 314, 315, 316]
const MOTOR_COMBUSTION_CYCLE: Array[int] = [58, 59, 78, 112]
const MOTOR_ELECTRIC_CYCLE: Array[int] = [23, 29, 30, 60]

static func normal_to_grid_offset(normal: Vector3, step: int = 3) -> Vector3i:
	var ax := absf(normal.x)
	var ay := absf(normal.y)
	var az := absf(normal.z)
	if ax >= ay and ax >= az:
		return Vector3i((1 if normal.x > 0.0 else -1) * step, 0, 0)
	elif ay >= ax and ay >= az:
		return Vector3i(0, (1 if normal.y > 0.0 else -1) * step, 0)
	return Vector3i(0, 0, (1 if normal.z > 0.0 else -1) * step)

static func apply_tool_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		apply_tool_material_recursive(child, mat)

static func calculate_modified_config(cfg: PartConfig, is_extender: bool) -> PartConfig:
	if cfg == null:
		return null

	if PartData.is_axle(cfg.part_type):
		var step: int = 3 if Input.is_key_pressed(KEY_SHIFT) else 1
		var cur_len: int = cfg.length_in_voxels if cfg.length_in_voxels > 0 else 3
		var new_len: int = mini(cur_len + step, PartData.MAX_EXTENDED_LENGTH) if is_extender else maxi(cur_len - step, 1)
		return null if new_len == cur_len else PartConfig.make(cfg.part_type, cfg.position, cfg.direction, cfg.rotation, new_len)

	if PartData.is_structure(cfg.part_type):
		var cur_len: int = cfg.length_in_voxels if cfg.length_in_voxels > 0 else 3
		var new_len: int = mini(cur_len + 3, PartData.MAX_EXTENDED_LENGTH) if is_extender else maxi(cur_len - 3, 3)
		return null if new_len == cur_len else PartConfig.make(cfg.part_type, cfg.position, cfg.direction, cfg.rotation, new_len)

	if PartData.is_gear(cfg.part_type):
		return _step_cycle(cfg, GEAR_CYCLE, is_extender, false)

	if PartData.is_wheel(cfg.part_type):
		var cycle: Array[int] = WHEEL_DIRT_CYCLE if WHEEL_DIRT_CYCLE.has(cfg.part_type) else (
			WHEEL_RACING_CYCLE if WHEEL_RACING_CYCLE.has(cfg.part_type) else WHEEL_STREET_CYCLE
		)
		return _step_cycle(cfg, cycle, is_extender, true)

	if PartData.is_motor(cfg.part_type):
		if MOTOR_COMBUSTION_CYCLE.has(cfg.part_type):
			return _step_cycle(cfg, MOTOR_COMBUSTION_CYCLE, is_extender, false)
		if MOTOR_ELECTRIC_CYCLE.has(cfg.part_type):
			return _step_cycle(cfg, MOTOR_ELECTRIC_CYCLE, is_extender, false)

	return null

static func _step_cycle(cfg: PartConfig, cycle: Array[int], is_extender: bool, use_idx_len: bool) -> PartConfig:
	var idx: int = cycle.find(cfg.part_type)
	if idx == -1:
		if not use_idx_len:
			return null
		idx = 0
	var new_idx: int = mini(idx + 1, cycle.size() - 1) if is_extender else maxi(idx - 1, 0)
	if new_idx == idx:
		return null
	var new_len: int = (new_idx + 1) if use_idx_len else cfg.length_in_voxels
	return PartConfig.make(cycle[new_idx], cfg.position, cfg.direction, cfg.rotation, new_len)
