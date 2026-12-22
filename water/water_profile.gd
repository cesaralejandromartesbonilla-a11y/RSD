## water_profile.gd — Parámetros de un volumen de agua (F1).
##
## Contrato de `ROADMAP_SEED_WATER_SYSTEM.md` §3.4.
##
## Separar el perfil del nodo permite reutilizar un mismo `WaterProfile` en
## varios `WaterVolume` (p. ej. todos los lagos de un bioma) y editarlo como
## recurso `.tres`. El volumen sólo aporta el recinto (AABB) y resuelve
## consultas; el perfil aporta la física.
##
## F1 sólo usa `level_y`, `is_dangerous`, `drag_linear`, `drag_quadratic` y
## `current_velocity`. Los campos de oleaje están declarados y se serializan,
## pero `waves_enabled` es **false por defecto** y nadie los evalúa todavía:
## son el gancho de F3, no comportamiento activo.

class_name WaterProfile
extends Resource

## Altura absoluta (Y mundo) de la lámina de agua, en metros.
@export var level_y: float = 0.0

## Agua que daña al vehículo y bloquea la construcción (efecto en F4).
@export var is_dangerous: bool = false

@export_group("Oleaje (F3 — inactivo)")
## Interruptor maestro del oleaje. F1 lo deja apagado: superficie plana.
@export var waves_enabled: bool = false
## Amplitud de la ola, en metros.
@export var wave_height: float = 0.35
## Longitud de onda, en metros.
@export var wave_length: float = 12.0
## Desplazamiento de fase por segundo, en m/s.
@export var wave_speed: float = 1.2
## Ruido de irregularidad (ref. `WaveNoise` de la referencia).
## NO se serializa en el mapa: si se necesita en F3, se recrea por código.
@export var wave_noise: FastNoiseLite = null

@export_group("Respuesta en el fluido")
## Coeficiente de arrastre lineal (1/s), aplicado al chasis sumergido.
@export var drag_linear: float = 1.6
## Coeficiente de arrastre cuadrático (1/m), término v².
@export var drag_quadratic: float = 0.35
## Corriente horizontal del volumen, en m/s. Y se ignora (agua horizontal).
@export var current_velocity: Vector3 = Vector3.ZERO

## Serializa sólo los campos escalares/vectoriales. `wave_noise` es un
## recurso y se omite a propósito (ver cabecera).
func to_dict() -> Dictionary:
	return {
		"level_y": level_y,
		"is_dangerous": is_dangerous,
		"waves_enabled": waves_enabled,
		"wave_height": wave_height,
		"wave_length": wave_length,
		"wave_speed": wave_speed,
		"drag_linear": drag_linear,
		"drag_quadratic": drag_quadratic,
		"current_velocity": { "x": current_velocity.x, "y": current_velocity.y, "z": current_velocity.z },
	}

## Aplica un diccionario de `to_dict()`. Los campos ausentes conservan su
## valor actual, así un JSON antiguo (o parcial) nunca revienta la carga.
func apply_dict(d: Dictionary) -> void:
	level_y = float(d.get("level_y", level_y))
	is_dangerous = bool(d.get("is_dangerous", is_dangerous))
	waves_enabled = bool(d.get("waves_enabled", waves_enabled))
	wave_height = float(d.get("wave_height", wave_height))
	wave_length = maxf(float(d.get("wave_length", wave_length)), 0.01)
	wave_speed = float(d.get("wave_speed", wave_speed))
	drag_linear = maxf(float(d.get("drag_linear", drag_linear)), 0.0)
	drag_quadratic = maxf(float(d.get("drag_quadratic", drag_quadratic)), 0.0)
	var cv: Variant = d.get("current_velocity", null)
	if cv is Dictionary:
		current_velocity = Vector3(
			float(cv.get("x", 0.0)), float(cv.get("y", 0.0)), float(cv.get("z", 0.0))
		)
