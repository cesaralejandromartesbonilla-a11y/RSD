class_name BurnerComponent
extends Node

## Componente modular de combustión térmica para hornos y procesadores (RSD)
signal fuel_started
signal fuel_depleted
signal burn_time_updated(remaining: float)

@export var is_always_burning: bool = false
@export var burn_rate: float = 1.0

var is_burning: bool = false
var remaining_burn_time: float = 0.0

func _process(delta: float) -> void:
	if is_always_burning:
		if not is_burning:
			is_burning = true
			fuel_started.emit()
		return

	if remaining_burn_time > 0.0:
		remaining_burn_time = max(0.0, remaining_burn_time - delta * burn_rate)
		burn_time_updated.emit(remaining_burn_time)
		if remaining_burn_time <= 0.0:
			if is_burning:
				is_burning = false
				fuel_depleted.emit()
		elif not is_burning:
			is_burning = true
			fuel_started.emit()
	else:
		if is_burning:
			is_burning = false
			fuel_depleted.emit()

func add_fuel(burn_seconds: float) -> void:
	if burn_seconds <= 0.0:
		return
	remaining_burn_time += burn_seconds
	if not is_burning:
		is_burning = true
		fuel_started.emit()
	burn_time_updated.emit(remaining_burn_time)

func get_remaining_time() -> float:
	return INF if is_always_burning else remaining_burn_time
