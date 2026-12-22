## aero_blocks.gd — Track T3: Superficies Aerodinámicas de Control
## Dueño exclusivo: driving/blocks/aero/
## PartTypes: 388..390
##
## Regla: este archivo y los providers de esta carpeta son del T3.
## Solo se añaden líneas a register_blocks(); no se toca nada más fuera.

extends RefCounted

const BlockRegistry = preload("res://driving/blocks/block_registry.gd")

const DIR := "res://driving/blocks/aero/"

## Punto de entrada llamado por BlockRegistry._ensure_initialized().
static func register_blocks() -> void:
	# T3 — providers implementados.
	BlockRegistry.register(388, DIR + "aileron_provider.gd")   # PART_AILERON
	BlockRegistry.register(389, DIR + "wing_fin_provider.gd")  # PART_WING_FIN
	BlockRegistry.register(390, DIR + "spoiler_provider.gd")   # PART_SPOILER
