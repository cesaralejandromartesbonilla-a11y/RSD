## propulsion_blocks.gd — Track T1: Propulsión
## Dueño exclusivo: driving/blocks/propulsion/
## PartTypes: 380..384
##
## Regla: este archivo y los providers de esta carpeta son del T1.
## Solo se añaden líneas a register_blocks(); no se toca nada más fuera.

extends RefCounted

const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

const DIR := "res://driving/blocks/propulsion/"

## Punto de entrada llamado por BlockRegistry._ensure_initialized().
static func register_blocks() -> void:
	# T1 — todos los providers de este track están implementados.
	BlockRegistry.register(380, DIR + "jet_engine_provider.gd")     # PART_JET_ENGINE
	BlockRegistry.register(381, DIR + "jet_gimbal_provider.gd")     # PART_JET_GIMBAL
	BlockRegistry.register(382, DIR + "rocket_engine_provider.gd")  # PART_ROCKET_ENGINE
	BlockRegistry.register(383, DIR + "propeller_provider.gd")      # PART_PROP_BLOCK
	BlockRegistry.register(384, DIR + "thruster_provider.gd")       # PART_THRUSTER_SPACE
	BlockRegistry.register(401, DIR + "water_turbine_provider.gd")  # PART_WATER_TURBINE
	BlockRegistry.register(402, DIR + "outboard_motor_provider.gd") # PART_OUTBOARD_MOTOR
