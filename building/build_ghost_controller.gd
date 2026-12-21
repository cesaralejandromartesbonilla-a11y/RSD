## build_ghost_controller.gd
## Raycasting, snapping (eje coaxial / grilla macro-micro) y actualización del
## ghost principal y su contraparte en Modo Espejo.

class_name BuildGhostController
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const MirrorSystemScript = preload("res://building/mirror_system.gd")
const BuildToolLogic = preload("res://building/build_tool_logic.gd")

static func apply_orientation(node: Node3D, part_type: int, dir: int, rot: int) -> void:
	if PartData.is_aero_surface(part_type) or PartData.is_structure(part_type) or PartData.is_motor(part_type):
		PartMeshFactory._apply_part_basis(node, dir, rot)
	else:
		PartMeshFactory._apply_direction_orientation(node, dir)

static func raycast_under_mouse(owner: Node3D, camera: Camera3D) -> Dictionary:
	if camera == null or owner.get_viewport() == null:
		return {}
	var mouse := owner.get_viewport().get_mouse_position()
	var vp_size := owner.get_viewport().get_visible_rect().size
	if mouse.x < 0 or mouse.y < 0 or mouse.x > vp_size.x or mouse.y > vp_size.y - 64.0:
		return {}
	var ray_o := camera.project_ray_origin(mouse)
	var ray_d := camera.project_ray_normal(mouse)
	var query := PhysicsRayQueryParameters3D.create(ray_o, ray_o + ray_d * 300.0)
	query.collision_mask = 0xFFFFFFFF
	return owner.get_world_3d().direct_space_state.intersect_ray(query)

static func resolve_placement(
	owner: Node3D,
	camera: Camera3D,
	graph: Node,
	part_type: int,
	default_dir: int,
	cell_size: float,
	micro_cell_size: float
) -> Dictionary:
	var mouse := owner.get_viewport().get_mouse_position()
	var vp_size := owner.get_viewport().get_visible_rect().size
	if mouse.x < 0 or mouse.y < 0 or mouse.x > vp_size.x or mouse.y > vp_size.y - 64.0:
		return { "visible": false }

	var ray_o := camera.project_ray_origin(mouse)
	var ray_d := camera.project_ray_normal(mouse)
	var query := PhysicsRayQueryParameters3D.create(ray_o, ray_o + ray_d * 300.0)
	query.collision_mask = 0xFFFFFFFF
	var result: Dictionary = owner.get_world_3d().direct_space_state.intersect_ray(query)
	var is_shift := Input.is_key_pressed(KEY_SHIFT)
	var step: int = 1 if is_shift else PartData.SUBDIVISIONS
	var can_mount_on_axle: bool = (
		PartData.is_gear(part_type) or PartData.is_wheel(part_type)
		or PartData.is_structure(part_type) or PartData.is_motor(part_type)
	)
	var gp := Vector3i.ZERO
	var effective_dir: int = default_dir

	if not result.is_empty():
		var col: Variant = result.get("collider")
		if col != null and (col as Object).has_meta("part_config"):
			var cfg: PartConfig = (col as Object).get_meta("part_config")
			if PartData.is_axle(cfg.part_type) and can_mount_on_axle:
				var fwd := PartConfig.get_direction_vector(cfg.direction)
				var axle_center := Vector3(cfg.position) * micro_cell_size
				var hit_pos: Vector3 = owner.to_local(result.get("position", owner.to_global(axle_center)))
				var snapped: int = int(round(((hit_pos - axle_center).dot(Vector3(fwd)) / micro_cell_size) / float(step))) * step
				var axle_len: int = maxi(1, cfg.length_in_voxels)
				var half_len: int = axle_len / 2
				gp = cfg.position + fwd * clampi(snapped, -half_len, axle_len - 1 - half_len)
				effective_dir = cfg.direction
			else:
				var normal: Vector3 = (owner.global_basis.inverse() * result.get("normal", Vector3.UP)).normalized()
				gp = cfg.position + BuildToolLogic.normal_to_grid_offset(normal, step)
		else:
			gp = _snap_plane_pos(owner.to_local(result.get("position", owner.global_position)), is_shift, cell_size, micro_cell_size)
	else:
		var hit: Variant = Plane(Vector3.UP, owner.global_position.y).intersects_ray(ray_o, ray_d)
		if hit == null:
			return { "visible": false }
		gp = _snap_plane_pos(owner.to_local(hit as Vector3), is_shift, cell_size, micro_cell_size)

	if can_mount_on_axle and graph != null:
		var part_in_cell: PartConfig = graph.get_part_at_voxel(gp)
		if part_in_cell != null and PartData.is_axle(part_in_cell.part_type):
			effective_dir = part_in_cell.direction

	return { "visible": true, "grid_pos": gp, "dir": effective_dir }

static func _snap_plane_pos(local_pos: Vector3, is_shift: bool, cell_size: float, micro_cell_size: float) -> Vector3i:
	if is_shift:
		return Vector3i(int(round(local_pos.x / micro_cell_size)), 0, int(round(local_pos.z / micro_cell_size)))
	return Vector3i(
		int(round(local_pos.x / cell_size)) * PartData.SUBDIVISIONS,
		0,
		int(round(local_pos.z / cell_size)) * PartData.SUBDIVISIONS
	)

static func update_mirror_ghost(
	mirror_ghost: Node3D,
	mirror_mesh: MeshInstance3D,
	temp_cfg: PartConfig,
	graph: Node,
	primary_valid: bool,
	mirror_active: bool,
	part_type: int,
	micro_cell_size: float,
	mat_ok: Material,
	mat_bad: Material
) -> void:
	if not is_instance_valid(mirror_ghost):
		return
	if not mirror_active or MirrorSystemScript.is_centerline_piece(temp_cfg):
		mirror_ghost.visible = false
		return
	var m_cfg := MirrorSystemScript.get_mirrored_config(temp_cfg)
	if m_cfg == null:
		mirror_ghost.visible = false
		return
	mirror_ghost.position = Vector3(m_cfg.position) * micro_cell_size
	apply_orientation(mirror_ghost, part_type, m_cfg.direction, m_cfg.rotation)
	var m_valid: bool = graph.can_place_part(m_cfg) and (graph.is_part_connected_to_graph(m_cfg) or primary_valid)
	if mirror_mesh != null:
		mirror_mesh.material_override = mat_ok if m_valid else mat_bad
	mirror_ghost.visible = true
