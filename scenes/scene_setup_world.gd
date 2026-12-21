## scene_setup_world.gd
## Gestión del piso del taller, contenedor de mundo generado y limpieza de ítems
## al alternar estados en SceneSetup.

class_name SceneSetupWorld
extends RefCounted

static func setup_floor(owner: Node3D, floor_half_size: float) -> void:
	var fb := owner.get_node_or_null("Floor") as StaticBody3D
	if fb == null:
		fb = StaticBody3D.new()
		fb.name = "Floor"
		owner.add_child(fb)

	var mi := owner.get_node_or_null("Floor/FloorMesh") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "FloorMesh"
		fb.add_child(mi)
	if mi.mesh == null:
		var pm := PlaneMesh.new()
		pm.size = Vector2(floor_half_size * 2.0, floor_half_size * 2.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.18, 0.20, 0.18)
		mat.roughness = 1.0
		mat.uv1_scale = Vector3(floor_half_size * 2.0, floor_half_size * 2.0, 1.0)
		pm.material = mat
		mi.mesh = pm

	var cs := owner.get_node_or_null("Floor/FloorCollision") as CollisionShape3D
	if cs == null:
		cs = CollisionShape3D.new()
		cs.name = "FloorCollision"
		fb.add_child(cs)
	if cs.shape == null:
		var box := BoxShape3D.new()
		box.size = Vector3(floor_half_size * 2.0, 0.1, floor_half_size * 2.0)
		cs.shape = box
		cs.position = Vector3(0, -0.05, 0)

static func set_workshop_floor_enabled(owner: Node3D, enabled: bool) -> void:
	var fb := owner.get_node_or_null("Floor") as StaticBody3D
	if fb:
		fb.visible = enabled
	var cs := owner.get_node_or_null("Floor/FloorCollision") as CollisionShape3D
	if cs:
		cs.disabled = not enabled

static func set_generated_world_active(world_container: Node3D, terrain_build_mode: Node3D, active: bool) -> void:
	if world_container:
		world_container.visible = active
		world_container.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
		set_subtree_collisions(world_container, active)
	if terrain_build_mode and terrain_build_mode.has_method("get_chunk_manager"):
		var cm = terrain_build_mode.call("get_chunk_manager")
		if cm and cm.has_method("set_collision_enabled"):
			cm.call("set_collision_enabled", active)

static func set_subtree_collisions(node: Node, enabled: bool) -> void:
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = not enabled
	for ch in node.get_children():
		set_subtree_collisions(ch, enabled)

static func cleanup_all_spawned_resources(owner: Node3D) -> void:
	if not owner.is_inside_tree() or owner.get_tree() == null:
		return
	var items: Array[Node] = owner.get_tree().get_nodes_in_group("pickable_items")
	for item in items:
		if is_instance_valid(item):
			item.queue_free()
	var root: Node = owner.get_tree().current_scene if owner.get_tree().current_scene != null else owner
	_recursive_cleanup_resources(root)

static func _recursive_cleanup_resources(node: Node) -> void:
	if not is_instance_valid(node):
		return
	for child in node.get_children():
		if is_instance_valid(child):
			if child is PickableItem or child.has_meta("item_data") or (child is RigidBody3D and "data" in child and child.get("data") != null and child.get("data") is ItemData):
				child.queue_free()
			else:
				_recursive_cleanup_resources(child)
