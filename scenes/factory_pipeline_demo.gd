class_name FactoryPipelineDemo
extends Node3D

## Escena de demostración física interactiva para el Pipeline de Factorías MVP (Etapa 6)

var total_ore_extracted: int = 0
var total_ingots_melted: int = 0
var total_plates_pressed: int = 0
var total_credits: int = 0

var lbl_stats: Label = null
var extractor: ResourceExtractor = null
var furnace: FurnaceMachine = null
var press: PressMachine = null
var sell_zone: SellZone = null
var hopper: StorageHopper = null

func _ready() -> void:
	_setup_environment()
	_setup_pipeline()
	_setup_hud()

func _setup_environment() -> void:
	# Iluminación
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)

	# Suelo base
	var floor_body = StaticBody3D.new()
	var floor_col = CollisionShape3D.new()
	var floor_box = BoxShape3D.new()
	floor_box.size = Vector3(20, 0.5, 30)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0, -0.25, 0)
	floor_body.add_child(floor_col)

	var floor_mesh = MeshInstance3D.new()
	var b_mesh = BoxMesh.new()
	b_mesh.size = Vector3(20, 0.5, 30)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.14, 0.16)
	b_mesh.material = mat
	floor_mesh.mesh = b_mesh
	floor_mesh.position = floor_col.position
	floor_body.add_child(floor_mesh)
	add_child(floor_body)

	# Cámara de observación
	var cam = Camera3D.new()
	add_child(cam)
	cam.position = Vector3(6.0, 5.0, 2.0)
	cam.look_at(Vector3(0.0, 0.5, 2.0))

func _setup_pipeline() -> void:
	# Recursos
	var ore_data = ItemData.new()
	ore_data.id = &"iron_ore"
	ore_data.item_name = "Mena de Hierro"
	ore_data.item_category = "raw"
	ore_data.mass = 1.5
	ore_data.base_value = 10
	ore_data.mesh_color = Color(0.55, 0.35, 0.20)

	var ingot_data = ItemData.new()
	ingot_data.id = &"iron_ingot"
	ingot_data.item_name = "Lingote de Hierro"
	ingot_data.item_category = "refined"
	ingot_data.mass = 1.0
	ingot_data.base_value = 35
	ingot_data.mesh_color = Color(0.85, 0.85, 0.90)

	var plate_data = ItemData.new()
	plate_data.id = &"reinforced_plate"
	plate_data.item_name = "Plancha Reforzada"
	plate_data.item_category = "component"
	plate_data.mass = 2.0
	plate_data.base_value = 110
	plate_data.mesh_color = Color(0.2, 0.55, 0.95)

	# Recetas
	var r_smelt = RecipeData.new()
	r_smelt.id = &"smelt_iron"
	r_smelt.recipe_name = "Fundición de Hierro"
	r_smelt.required_items = [ore_data]
	r_smelt.result_item = ingot_data
	r_smelt.craft_time = 2.0

	var r_press = RecipeData.new()
	r_press.id = &"press_plate"
	r_press.recipe_name = "Prensado 2:1"
	r_press.required_items = [ingot_data, ingot_data]
	r_press.result_item = plate_data
	r_press.craft_time = 2.5

	# 1. Extractor (Z = -6.0)
	extractor = ResourceExtractor.new()
	extractor.resource_data = ore_data
	extractor.extraction_interval = 3.0
	extractor.position = Vector3(0, 0.0, -6.0)
	extractor.resource_spawned.connect(func(_it):
		total_ore_extracted += 1
		_update_hud()
	)
	add_child(extractor)

	# Cinta 1 (Z = -4.5 a -2.5)
	var belt1 = ConveyorBelt3D.new()
	belt1.length = 2.0
	belt1.belt_speed = 1.8
	belt1.position = Vector3(0, 0.0, -3.5)
	add_child(belt1)

	# 2. Horno (Z = -1.5)
	furnace = FurnaceMachine.new()
	furnace.input_recipe = r_smelt
	furnace.position = Vector3(0, 0.0, -1.5)
	furnace.ingot_produced.connect(func(_it):
		total_ingots_melted += 1
		_update_hud()
	)
	add_child(furnace)

	# Cinta 2 (Z = 0.0 a 2.0)
	var belt2 = ConveyorBelt3D.new()
	belt2.length = 2.2
	belt2.belt_speed = 1.8
	belt2.position = Vector3(0, 0.0, 0.8)
	add_child(belt2)

	# 3. Prensa Combinadora 2:1 (Z = 2.8)
	press = PressMachine.new()
	press.combination_recipe = r_press
	press.position = Vector3(0, 0.0, 2.8)
	press.plate_produced.connect(func(_it):
		total_plates_pressed += 1
		_update_hud()
	)
	add_child(press)

	# Cinta 3 (Z = 4.2 a 6.2)
	var belt3 = ConveyorBelt3D.new()
	belt3.length = 2.0
	belt3.belt_speed = 1.8
	belt3.position = Vector3(0, 0.0, 4.8)
	add_child(belt3)

	# 4. Zona de Venta / Liquidación (Z = 6.8)
	sell_zone = SellZone.new()
	sell_zone.position = Vector3(0, 0.2, 6.8)
	sell_zone.item_sold.connect(func(_it, _val, tot):
		total_credits = tot
		_update_hud()
	)
	add_child(sell_zone)

func _setup_hud() -> void:
	var canvas = CanvasLayer.new()
	add_child(canvas)

	var panel = PanelContainer.new()
	panel.offset_left = 20
	panel.offset_top = 20
	panel.offset_right = 360
	panel.offset_bottom = 210

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.13, 0.88)
	style.set_corner_radius_all(8)
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.2, 0.7, 1.0, 0.6)
	panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(panel)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	lbl_stats = Label.new()
	lbl_stats.add_theme_font_size_override("font_size", 14)
	lbl_stats.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	margin.add_child(lbl_stats)

	_update_hud()

func _update_hud() -> void:
	if lbl_stats == null:
		return
	lbl_stats.text = (
		"🏭 RSD FACTORÍAS — PIPELINE MVP\n" +
		"────────────────────────────\n" +
		"⛰️ Menas Extraídas: %d\n" % total_ore_extracted +
		"🔥 Lingotes Fundidos: %d\n" % total_ingots_melted +
		"⚙️ Planchas Prensadas (2:1): %d\n" % total_plates_pressed +
		"💰 Créditos Ganados: $%d\n" % total_credits +
		"────────────────────────────\n" +
		"Extractor ➔ Cinta 1 ➔ Horno ➔ Cinta 2 ➔ Prensa ➔ Venta"
	)
