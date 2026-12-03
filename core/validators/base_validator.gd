## base_validator.gd
## Interfaz base y contrato común para los validadores especializados independientes
## (Sección 5 de docs/screwdriver-mvp-diseno.md).
## Cada sección produce estadísticas independientes antes de generar el vehículo.

class_name BaseValidator
extends RefCounted

const PartConfig = preload("res://core/part_config.gd")

enum ValidationStatus {
	OK = 0,
	WARNING = 1,
	ERROR = 2,
	PENDING = 3
}

var status: ValidationStatus = ValidationStatus.PENDING
var message: String = ""
var last_graph_hash: int = 0
var last_validation_time_msec: int = 0

## Ejecuta la validación sobre el grafo de piezas.
## Debe ser sobreescrito por cada validador especializado.
func validate(graph: Object) -> ValidationStatus:
	push_error("validate() debe ser sobreescrito por la subclase.")
	return ValidationStatus.ERROR

## Comprueba si las piezas modificadas impactan a este validador.
## Permite evitar recálculos redundantes (Punto de Cambio / Memoria del Validador).
func is_affected_by_change(modified_configs: Array) -> bool:
	return true

## Recálculo parcial desde el Punto de Cambio.
func recalculate_from_change_point(graph: Object, modified_configs: Array) -> ValidationStatus:
	return validate(graph)

## Genera un hash compacto de la composición del grafo para evitar recálculos si no hubo cambios.
func compute_graph_hash(graph: Object) -> int:
	if graph == null:
		return 0
	var configs: Array = graph.get_all_configs()
	var h: int = 17
	for raw in configs:
		var c := raw as PartConfig
		h = ((h * 31) & 0x7FFFFFFF) + c.compute_hash()
	return h
