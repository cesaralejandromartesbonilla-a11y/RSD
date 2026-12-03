class_name FactoryItemRegistry
extends RefCounted

## Registro centralizado de recursos (ItemData) y recetas industriales (RecipeData) en RSD

static var _cached_items: Dictionary = {}
static var _cached_recipes: Dictionary = {}

static func get_item(item_id: StringName) -> ItemData:
	if _cached_items.has(item_id):
		return _cached_items[item_id]

	var item := ItemData.new()
	item.id = item_id

	match item_id:
		&"iron_ore":
			item.item_name = "Mena de Hierro"
			item.item_category = "raw"
			item.mass = 1.2
			item.base_value = 10
			item.mesh_color = Color(0.55, 0.35, 0.20)
		&"copper_ore":
			item.item_name = "Mena de Cobre"
			item.item_category = "raw"
			item.mass = 1.1
			item.base_value = 12
			item.mesh_color = Color(0.80, 0.42, 0.18)
		&"coal":
			item.item_name = "Carbón Mineral"
			item.item_category = "fuel"
			item.mass = 0.9
			item.base_value = 8
			item.mesh_color = Color(0.15, 0.16, 0.18)
		&"iron_ingot":
			item.item_name = "Lingote de Hierro"
			item.item_category = "refined"
			item.mass = 1.0
			item.base_value = 35
			item.mesh_color = Color(0.85, 0.85, 0.90)
		&"reinforced_plate":
			item.item_name = "Plancha Reforzada"
			item.item_category = "component"
			item.mass = 2.0
			item.base_value = 110
			item.mesh_color = Color(0.25, 0.45, 0.85)
		_:
			item.item_name = "Item %s" % str(item_id)
			item.mass = 1.0
			item.base_value = 5

	_cached_items[item_id] = item
	return item

static func get_recipe(recipe_id: StringName) -> RecipeData:
	if _cached_recipes.has(recipe_id):
		return _cached_recipes[recipe_id]

	var recipe := RecipeData.new()
	recipe.id = recipe_id

	match recipe_id:
		&"smelt_iron":
			recipe.recipe_name = "Fundición de Mena de Hierro"
			recipe.required_items = [get_item(&"iron_ore")]
			recipe.result_item = get_item(&"iron_ingot")
			recipe.output_count = 1
			recipe.craft_time = 1.5
		&"press_plate":
			recipe.recipe_name = "Prensado de Plancha Reforzada"
			recipe.required_items = [get_item(&"iron_ingot"), get_item(&"iron_ingot")]
			recipe.result_item = get_item(&"reinforced_plate")
			recipe.output_count = 1
			recipe.craft_time = 2.0
		_:
			recipe.recipe_name = "Receta %s" % str(recipe_id)

	_cached_recipes[recipe_id] = recipe
	return recipe
