## water_query.gd — Resultado tipado de una consulta de agua (F1).
##
## Contrato congelado de `ROADMAP_SEED_WATER_SYSTEM.md` §3.3.
##
## `depth` es NEGATIVO cuando el punto está por encima de la superficie. Esa
## decisión (W-decisión 3.3) permite que flotador y hover compartan el mismo
## dato sin ramas: `frac = clamp(depth, 0, radius) / radius` funciona en ambos.
##
## Se crea una instancia por consulta y se descarta: es `RefCounted`, sin
## estado compartido, para que `query_at()` sea puro y determinista.

class_name WaterQuery
extends RefCounted

## ¿Hay un volumen de agua con perfil válido en este punto?
var valid: bool = false

## Metros bajo la superficie del agua. Negativo = sobre ella.
var depth: float = 0.0

## Atajo de `depth > 0`. En la superficie exacta (depth == 0) es `false`.
var is_underwater: bool = false

## Altura absoluta (Y mundo) de la superficie en ese punto.
var surface_y: float = 0.0

## Normal de la superficie. Plana = +Y. Las olas (F3) la inclinarán.
var surface_normal: Vector3 = Vector3.UP

## Velocidad horizontal del fluido (corriente / ola). Sólo componente XZ.
var current: Vector3 = Vector3.ZERO

## Agua que daña / bloquea construcción (F4 le da efecto).
var is_dangerous: bool = false

func _to_string() -> String:
	if not valid:
		return "WaterQuery(invalid)"
	return "WaterQuery(depth=%.2f, underwater=%s, surf_y=%.2f, dangerous=%s)" % [
		depth, str(is_underwater), surface_y, str(is_dangerous)
	]
