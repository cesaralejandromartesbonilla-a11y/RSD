## lift_blocks.gd — Track T2: Sustentación / Flotación
## Dueño exclusivo: driving/blocks/lift/
## PartTypes: 385..387
##
## Regla: este archivo y los providers de esta carpeta son del T2.
## Solo se añaden líneas a register_blocks(); no se toca nada más fuera.

extends RefCounted

const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

const DIR := "res://driving/blocks/lift/"

## Punto de entrada llamado por BlockRegistry._ensure_initialized().
static func register_blocks() -> void:
	# T2 — descomentar cada línea al implementar el provider correspondiente.
	BlockRegistry.register(385, DIR + "hover_provider.gd")     # PART_HOVER_BLOCK
	BlockRegistry.register(386, DIR + "balloon_provider.gd")   # PART_AIR_BALLOON
	BlockRegistry.register(387, DIR + "buoyancy_provider.gd")  # PART_BUOYANCY_FLOAT
	BlockRegistry.register(400, DIR + "buoyancy_provider.gd")  # PART_PONTOON_1X1
