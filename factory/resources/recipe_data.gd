class_name RecipeData
extends Resource

## Definición de Recurso de Receta para Procesadores Industriales (RSD)
@export var id: StringName = &""
@export var recipe_name: String = "Receta"
## Lista de items requeridos como ingredientes (ItemData).
## Para requerir múltiples unidades del mismo tipo (ej. prensa 2:1), agregar la referencia múltiples veces.
@export var required_items: Array = []
@export var result_item: ItemData = null
@export var output_count: int = 1
@export var craft_time: float = 2.0
@export var requires_fuel: bool = false
@export var requires_power: bool = false
