## logic_blocks.gd — Track T5: Lógica y Sensores
## Dueño exclusivo: driving/blocks/logic/
## PartTypes: 394..399
##
## Regla: este archivo y los providers de esta carpeta son del T5.
## Solo se añaden líneas a register_blocks(); no se toca nada más fuera.
##
## Nota: este track NO aplica fuerzas. Los providers aquí calculan señales y
## escriben en `signal_bus.gd`, un registro de señales por nombre compartido
## por todos los bloques del mismo vehículo (ver bus por meta en la raíz).
## Las compuertas (397..399) leen por nombre con defaults "speed"/"angle" y se
## pueden reenrutar con metas `input_a`/`input_b`/`output` en el PartConfig.

extends RefCounted

const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

const DIR := "res://driving/blocks/logic/"

## Punto de entrada llamado por BlockRegistry._ensure_initialized().
static func register_blocks() -> void:
	# T5 — descomentar cada línea al implementar el provider correspondiente.
	BlockRegistry.register(394, DIR + "speed_sensor_provider.gd")    # PART_SENSOR_SPEED
	BlockRegistry.register(395, DIR + "angle_sensor_provider.gd")    # PART_SENSOR_ANGLE
	BlockRegistry.register(396, DIR + "altitude_sensor_provider.gd") # PART_SENSOR_ALTITUDE
	BlockRegistry.register(397, DIR + "logic_and_provider.gd")       # PART_LOGIC_AND
	BlockRegistry.register(398, DIR + "logic_or_provider.gd")        # PART_LOGIC_OR
	BlockRegistry.register(399, DIR + "logic_not_provider.gd")       # PART_LOGIC_NOT
