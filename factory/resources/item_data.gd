class_name ItemData
extends Resource

## Definición de Recurso de Datos para Ítems del Sistema de Factorías (RSD)
@export var id: StringName = &""
@export var item_name: String = "Item"
@export var item_category: String = "general" # "raw", "refined", "component", "fuel"
@export var mass: float = 1.0
@export var base_value: int = 10
@export var stack_size: int = 16
@export var mesh_color: Color = Color(0.7, 0.7, 0.7)
@export var item_mesh: Mesh = null
@export var item_groups: Array[String] = []

# Campos de compatibilidad con módulos de referencia
@export var is_tool: bool = false
@export var is_edible: bool = false
@export var nutrition_value: float = 0.0
@export var seed_data: Resource = null
