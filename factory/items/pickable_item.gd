# DEUDA TÉCNICA: DT-601
# Script adaptado de ref/PickableItem.gd (342 líneas) por requerimiento explícito del usuario
# para reutilizar la lógica física y compatibilidad de absorción en máquinas.
# Estado: Aprobado temporalmente. Planificado desacoplamiento en PhysicalPickable + ItemInteractionHandler.

extends RigidBody3D
class_name PickableItem

@export var data: ItemData
@export var signals: bool = false

@onready var collision: CollisionShape3D = get_node_or_null("CollisionShape3D")

var ghost_mesh: MeshInstance3D = null
var mesh_instance: Node3D = null
var visual_tween: Tween = null
var esta_resaltado: bool = false
var is_being_absorbed: bool = false

func _ready() -> void:
	continuous_cd = true # Evita tunneling en cintas transportadoras
	
	if signals:
		print("PickableItem: cargando objeto...")
	if data == null:
		if signals: printerr("PickableItem generado sin datos en: ", global_position)
		return

	mass = max(0.1, data.mass)

	# 1. GENERACIÓN DINÁMICA DEL MODELO 3D
	_setup_visual_mesh()

	# 2. GENERACIÓN DINÁMICA DE FORMA DE COLISIÓN (Si no viene en escena)
	_setup_collision_shape()

	# 3. CONFIGURACIÓN DE METADATOS Y GRUPOS
	if "item_groups" in data and data.item_groups.size() > 0:
		for group_name in data.item_groups:
			add_to_group(group_name)

	if data.is_edible:
		set_meta("current_capacity", data.nutrition_value)
		set_meta("max_capacity", data.nutrition_value)

	add_to_group("pickable_items")
	activate_ghost_mode()

	if signals:
		print("PickableItem: carga completada - ", data.item_name)

func _setup_visual_mesh() -> void:
	if mesh_instance != null:
		return
	var nueva_malla = MeshInstance3D.new()
	if data.item_mesh != null:
		nueva_malla.mesh = data.item_mesh
	else:
		# Fallback procedural greybox con color del ItemData
		var box = BoxMesh.new()
		box.size = Vector3(0.35, 0.35, 0.35)
		var mat = StandardMaterial3D.new()
		mat.albedo_color = data.mesh_color
		mat.roughness = 0.5
		box.material = mat
		nueva_malla.mesh = box
	mesh_instance = nueva_malla
	add_child(mesh_instance)

func _setup_collision_shape() -> void:
	if collision == null:
		collision = get_node_or_null("CollisionShape3D")
	if collision == null:
		collision = CollisionShape3D.new()
		var box_shape = BoxShape3D.new()
		box_shape.size = Vector3(0.36, 0.36, 0.36)
		collision.shape = box_shape
		add_child(collision)

func smooth_absorb_to(target_pos: Vector3, duration: float = 0.25) -> void:
	if is_being_absorbed:
		return
	is_being_absorbed = true
	freeze = true
	if collision:
		collision.disabled = true
	if is_inside_tree() and get_tree() != null:
		var tw = create_tween().set_parallel(true).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(self, "global_position", target_pos, duration)
		if mesh_instance:
			tw.tween_property(mesh_instance, "scale", Vector3.ZERO, duration)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()

func desprender_segmento(area_objetivo: Area3D) -> void:
	if not is_instance_valid(area_objetivo): return

	var mundo = get_tree().current_scene
	var scene_path = get_scene_file_path()
	if scene_path == "": scene_path = "res://factory/items/pickable_item.tscn"

	var transform_real = area_objetivo.global_transform

	var n_item = null
	if ResourceLoader.exists(scene_path):
		n_item = load(scene_path).instantiate() as PickableItem
	else:
		n_item = PickableItem.new()

	if mundo:
		mundo.add_child(n_item)
	else:
		add_sibling(n_item)
	n_item.global_transform = transform_real

	if n_item.has_node("CollisionShape3D"):
		n_item.get_node("CollisionShape3D").queue_free()

	var vis = area_objetivo.get_node_or_null("VisualNode")
	var shp = area_objetivo.get_node_or_null("ShapeNode")

	if is_instance_valid(vis) and is_instance_valid(shp):
		area_objetivo.remove_child(vis)
		area_objetivo.remove_child(shp)

		n_item.add_child(vis)
		n_item.add_child(shp)
		vis.transform = Transform3D.IDENTITY
		shp.transform = Transform3D.IDENTITY

		n_item.collision = shp
		n_item.mesh_instance = vis

		if area_objetivo.has_meta("item_recompensa"):
			n_item.data = area_objetivo.get_meta("item_recompensa")
		else:
			_generar_data_ficticia_por_tipo(n_item, 0)

		n_item.inicializar_objeto()

		var impulso = Vector3(randf_range(-1.2, 1.2), randf_range(1.6, 2.4), randf_range(-1.2, 1.2))
		n_item.apply_central_impulse(impulso)

	area_objetivo.queue_free()

	await get_tree().process_frame
	var componentes_restantes = 0
	for child in get_children():
		if child is Area3D and child.is_in_group("segmentos_interactivos"):
			componentes_restantes += 1

	if componentes_restantes == 0:
		queue_free()

func dañar_segmento_interno(area_objetivo: Area3D, cantidad_daño: float) -> void:
	if not is_instance_valid(area_objetivo) or not area_objetivo.has_meta("es_segmento"): return

	var vida = area_objetivo.get_meta("vida_actual") - cantidad_daño
	area_objetivo.set_meta("vida_actual", max(0.0, vida))

	var vis = area_objetivo.get_meta("visual_node") as Node3D
	if vis:
		var tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
		tween.tween_property(vis, "scale", Vector3.ONE * 0.7, 0.05)
		tween.tween_property(vis, "scale", Vector3.ONE, 0.1)

	if vida <= 0.0:
		var mundo = get_tree().current_scene
		var scene_path = get_scene_file_path()
		if scene_path == "": scene_path = "res://factory/items/pickable_item.tscn"

		var transform_real = area_objetivo.global_transform

		var n_item = null
		if ResourceLoader.exists(scene_path):
			n_item = load(scene_path).instantiate() as PickableItem
		else:
			n_item = PickableItem.new()

		if mundo:
			mundo.add_child(n_item)
		else:
			add_sibling(n_item)
		n_item.global_transform = transform_real

		if n_item.has_node("CollisionShape3D"):
			n_item.get_node("CollisionShape3D").queue_free()

		var shp = area_objetivo.get_meta("shape_node") as CollisionShape3D
		if shp and vis:
			area_objetivo.remove_child(vis)
			area_objetivo.remove_child(shp)

			n_item.add_child(vis)
			n_item.add_child(shp)
			vis.transform = Transform3D.IDENTITY
			shp.transform = Transform3D.IDENTITY

			n_item.collision = shp
			n_item.mesh_instance = vis

			var recompensa = area_objetivo.get_meta("item_recompensa")
			if recompensa:
				n_item.data = recompensa
			else:
				_generar_data_ficticia_por_tipo(n_item, int(area_objetivo.get_meta("tipo_segmento", 0)))

			n_item.inicializar_objeto()

			var impulso = Vector3(randf_range(-1.0, 1.0), randf_range(1.5, 2.5), randf_range(-1.0, 1.0))
			n_item.apply_central_impulse(impulso)

		area_objetivo.queue_free()

		await get_tree().process_frame
		var componentes_restantes = 0
		for child in get_children():
			if child is Area3D and child.is_in_group("segmentos_interactivos"):
				componentes_restantes += 1

		if componentes_restantes == 0:
			queue_free()

func _generar_data_ficticia_por_tipo(item_objetivo: PickableItem, tipo_segmento: int) -> void:
	var datos_ficticios = ItemData.new()
	datos_ficticios.item_category = "material"
	datos_ficticios.is_tool = false
	datos_ficticios.is_edible = false

	match tipo_segmento:
		0: datos_ficticios.item_name = "Mena de Hierro"
		1: datos_ficticios.item_name = "Fragmento Mineral"
		_: datos_ficticios.item_name = "Material Bruto"

	item_objetivo.data = datos_ficticios

func inicializar_objeto() -> void:
	if data == null: return
	_setup_visual_mesh()
	_setup_collision_shape()

	if "item_groups" in data and data.item_groups.size() > 0:
		for group_name in data.item_groups:
			add_to_group(group_name)

	if data.is_edible:
		set_meta("current_capacity", data.nutrition_value)
		set_meta("max_capacity", data.nutrition_value)

	add_to_group("pickable_items")
	activate_ghost_mode()

func set_picked_up(is_picked: bool) -> void:
	freeze = is_picked
	if collision:
		collision.disabled = is_picked

func resaltar_objeto(activar: bool) -> void:
	if not mesh_instance or esta_resaltado == activar: return
	esta_resaltado = activar

	if visual_tween:
		visual_tween.kill()

	visual_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

	var escala_base = 1.0
	if has_meta("current_capacity") and has_meta("max_capacity"):
		escala_base = max(0.2, get_meta("current_capacity") / get_meta("max_capacity"))

	var multiplicador = 1.25 if activar else 1.0
	var escala_final = Vector3.ONE * (escala_base * multiplicador)

	visual_tween.tween_property(mesh_instance, "scale", escala_final, 0.15)

func consume(amount: float) -> bool:
	if not has_meta("current_capacity"): return false

	var current = get_meta("current_capacity")
	current -= amount
	set_meta("current_capacity", current)

	if mesh_instance:
		var max_cap = get_meta("max_capacity")
		var scale_factor = max(0.2, current / max_cap)
		if esta_resaltado: scale_factor *= 1.25
		mesh_instance.scale = Vector3(scale_factor, scale_factor, scale_factor)

	if current <= 0:
		queue_free()
		return true
	return false

func update_ghost_placement(hit_position: Vector3, is_valid_terrain: bool) -> void:
	if ghost_mesh == null:
		_spawn_ghost_hologram()

	if ghost_mesh:
		ghost_mesh.global_position = hit_position
		var mat = ghost_mesh.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = Color(0, 1, 0, 0.4) if is_valid_terrain else Color(1, 0, 0, 0.4)

func remove_ghost() -> void:
	if ghost_mesh and is_instance_valid(ghost_mesh):
		ghost_mesh.queue_free()
	ghost_mesh = null

func _spawn_ghost_hologram() -> void:
	if data == null: return

	ghost_mesh = MeshInstance3D.new()
	if data.item_mesh:
		ghost_mesh.mesh = data.item_mesh
	else:
		var b = BoxMesh.new()
		b.size = Vector3(0.35, 0.35, 0.35)
		ghost_mesh.mesh = b

	var ghost_mat = StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(0, 1, 0, 0.4)
	ghost_mesh.material_override = ghost_mat

	var scn = get_tree().current_scene if get_tree() else null
	if scn:
		scn.add_child(ghost_mesh)
	else:
		add_sibling(ghost_mesh)

func save_data() -> Dictionary:
	var save_dict = {
		"filename": get_scene_file_path(),
		"parent": str(get_parent().get_path()) if get_parent() else "",
		"pos_x": global_position.x,
		"pos_y": global_position.y,
		"pos_z": global_position.z,
		"rot_x": global_rotation.x,
		"rot_y": global_rotation.y,
		"rot_z": global_rotation.z,
		"data_path": ""
	}

	if data != null:
		save_dict["data_path"] = data.resource_path

	if has_meta("current_capacity"):
		save_dict["current_capacity"] = get_meta("current_capacity")

	return save_dict

func load_data(save_dict: Dictionary) -> void:
	global_position = Vector3(save_dict["pos_x"], save_dict["pos_y"], save_dict["pos_z"])
	global_rotation = Vector3(save_dict["rot_x"], save_dict["rot_y"], save_dict["rot_z"])

	if save_dict.get("data_path", "") != "":
		data = load(save_dict["data_path"])
		inicializar_objeto()

	if save_dict.has("current_capacity") and has_meta("current_capacity"):
		set_meta("current_capacity", save_dict["current_capacity"])
		if mesh_instance and has_meta("max_capacity"):
			var scale_factor = max(0.2, save_dict["current_capacity"] / get_meta("max_capacity"))
			mesh_instance.scale = Vector3(scale_factor, scale_factor, scale_factor)

	activate_ghost_mode()

func activate_ghost_mode() -> void:
	if collision == null: return
	if not is_inside_tree(): return
	var original_mask = collision_mask
	var original_layer = collision_layer

	collision_layer = 0
	collision_mask = 1

	var tree = get_tree()
	if tree != null:
		await tree.create_timer(0.3).timeout

	if is_instance_valid(self) and not freeze:
		collision_mask = original_mask
		collision_layer = original_layer
