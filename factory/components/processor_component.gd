class_name ProcessorComponent
extends Node

## Máquina de estados FSM para procesado industrial de recetas en tiempo real (RSD)
signal progress_updated(percent: float)
signal status_changed(msg: String)
signal request_spawn_drop(item, count: int)
signal machine_state_changed(state: String)
signal recipe_completed(recipe)

enum FuelMode { NONE = 0, OPTIONAL = 1, REQUIRED = 2 }

@export_group("Conexiones Modulares")
@export var input_inv: InventoryComponent
@export var fuel_inv: InventoryComponent
@export var output_inv: InventoryComponent
@export var burner: BurnerComponent

@export_group("Configuración Operativa")
@export var is_machine_enabled: bool = true
@export var is_automatic: bool = true
@export var recipes: Array = []
@export var fuel_mode: FuelMode = FuelMode.NONE
@export var debug_logs: bool = false

var current_recipe: RecipeData = null
var progress: float = 0.0
var current_state: String = "IDLE"

func _ready() -> void:
	if input_inv:
		input_inv.inventory_changed.connect(_on_inventory_changed)
	if output_inv:
		output_inv.inventory_changed.connect(_on_inventory_changed)

func _process(delta: float) -> void:
	step_process(delta)

func step_process(delta: float) -> void:
	if not is_machine_enabled:
		_change_state("OFF")
		return

	# 1. Comprobación de combustible si es requerido
	if fuel_mode != FuelMode.NONE and burner != null:
		if not burner.is_burning and fuel_inv != null and not fuel_inv.is_empty():
			var fuel_item = fuel_inv.stored_items[0]
			burner.add_fuel(20.0)
			fuel_inv.remove_item(fuel_item)

		if not burner.is_burning and fuel_mode == FuelMode.REQUIRED:
			_change_state("NO_FUEL")
			if progress > 0.0:
				progress = max(0.0, progress - delta * 0.5)
			return

	# 2. Si no hay receta activa y es automática, buscar receta disponible
	if current_recipe == null and is_automatic:
		_check_for_available_recipes()

	# 3. Ejecución de la receta activa
	if current_recipe != null:
		if not _can_output_recipe(current_recipe):
			_change_state("JAMMED")
		else:
			_change_state("WORKING")
			_advance_recipe(delta)
	else:
		_change_state("IDLE")

func _check_for_available_recipes() -> void:
	for r in recipes:
		if r == null: continue
		if _has_ingredients(r) and _can_output_recipe(r):
			current_recipe = r
			progress = 0.0
			_change_state("WORKING")
			status_changed.emit("Iniciando: " + r.recipe_name)
			if debug_logs:
				print("ProcessorComponent: Receta iniciada - ", r.recipe_name)
			return

func _has_ingredients(recipe: RecipeData) -> bool:
	if recipe.required_items.is_empty():
		return true
	if input_inv == null:
		return false

	# Contar multiset de ingredientes necesarios
	var needed: Dictionary = {}
	for req in recipe.required_items:
		if req == null: continue
		var key = req.item_name
		needed[key] = needed.get(key, 0) + 1

	for key in needed:
		var available = input_inv.get_item_count(key)
		if available < needed[key]:
			return false
	return true

func _can_output_recipe(recipe: RecipeData) -> bool:
	if recipe.result_item == null:
		return true
	if output_inv == null:
		return true # Si no hay output_inv, se expulsa físicamente al mundo
	return output_inv.can_accept(recipe.result_item)

func _advance_recipe(delta: float) -> void:
	progress += delta
	var craft_time = max(0.05, current_recipe.craft_time)
	var ratio = clampf(progress / craft_time, 0.0, 1.0)
	progress_updated.emit(ratio)

	if progress >= craft_time:
		_finalize_recipe()

func _finalize_recipe() -> void:
	var finished_recipe = current_recipe
	# Consumir ingredientes del input_inv
	if input_inv != null:
		for req in finished_recipe.required_items:
			if req != null:
				input_inv.extract_item_by_name(req.item_name)

	# Entregar producto
	if finished_recipe.result_item != null:
		var count = max(1, finished_recipe.output_count)
		var stored_all = true
		if output_inv != null:
			for i in range(count):
				if not output_inv.add_item(finished_recipe.result_item):
					stored_all = false
					request_spawn_drop.emit(finished_recipe.result_item, count - i)
					break
		else:
			request_spawn_drop.emit(finished_recipe.result_item, count)

	recipe_completed.emit(finished_recipe)
	status_changed.emit("Listo: " + finished_recipe.recipe_name)
	current_recipe = null
	progress = 0.0
	progress_updated.emit(0.0)

	# Verificar si hay otra receta lista inmediatamente
	if is_automatic:
		_check_for_available_recipes()

func _change_state(new_state: String) -> void:
	if current_state != new_state:
		current_state = new_state
		machine_state_changed.emit(current_state)

func _on_inventory_changed() -> void:
	if is_automatic and current_recipe == null and is_machine_enabled:
		_check_for_available_recipes()
