## control_blocks.gd — Track T4: Control y Game Feel
## Dueño exclusivo: driving/blocks/control/
## PartTypes: 391..393
##
## Regla: este archivo y los providers de esta carpeta son del T4.
## Solo se añaden líneas a register_blocks(); no se toca nada más fuera.
##
## Nota de diseño: estos bloques mueven comportamiento que hoy vive dentro de
## ArcadeDriveBackend (auto-enderezado, control aéreo). El backend mantiene sus
## valores por defecto para no romper vehículos existentes; los bloques suman.

extends RefCounted

const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

const DIR := "res://driving/blocks/control/"

## Punto de entrada llamado por BlockRegistry._ensure_initialized().
static func register_blocks() -> void:
	BlockRegistry.register(391, DIR + "gyro_stabilizer_provider.gd")  # PART_GYRO_STABILIZER
	BlockRegistry.register(392, DIR + "air_control_provider.gd")      # PART_AIR_CONTROL
	BlockRegistry.register(393, DIR + "steer_squeezer_provider.gd")   # PART_STEER_SQUEEZER
