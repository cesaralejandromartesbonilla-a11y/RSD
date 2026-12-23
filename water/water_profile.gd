## water_profile.gd — Parámetros de un volumen de agua (F1).
##
## Contrato de `ROADMAP_SEED_WATER_SYSTEM.md` §3.4.
##
## Separar el perfil del nodo permite reutilizar un mismo `WaterProfile` en
## varios `WaterVolume` (p. ej. todos los lagos de un bioma) y editarlo como
## recurso `.tres`. El volumen sólo aporta el recinto (AABB) y resuelve
## consultas; el perfil aporta la física.
##
## F1 usa `level_y` e `is_dangerous`; F2 consume `drag_linear`,
## `drag_quadratic`, `current_velocity` y los multiplicadores lateral/vertical
## a través de `water_forces.gd`. F3 evalúa `waves_enabled` (sólo si es true)
## con la fórmula de `water_waves.gd`; por defecto la superficie sigue plana.

class_name WaterProfile
extends Resource

## Altura absoluta (Y mundo) de la lámina de agua, en metros.
@export var level_y: float = 0.0

## Agua que daña al vehículo y bloquea la construcción (efecto en F4).
@export var is_dangerous: bool = false

@export_group("Oleaje (F3)")
## Interruptor maestro del oleaje. Por defecto apagado: superficie plana.
@export var waves_enabled: bool = false
## Amplitud de la ola, en metros.
@export var wave_height: float = 0.55
## Longitud de onda, en metros.
@export var wave_length: float = 12.0
## Desplazamiento de fase por segundo, en m/s.
@export var wave_speed: float = 1.2
## Dirección de propagación en el plano XZ (se normaliza; cero = +X).
@export var wave_direction: Vector2 = Vector2(1.0, 0.0)
## Reservado. F3 usa dos senos direccionales (`water_waves.gd`) en vez de
## `FastNoiseLite`, porque el ruido no se serializa en el mapa y rompería la
## sincronía exacta entre física y shader. Se conserva por compatibilidad.
@export var wave_noise: FastNoiseLite = null

@export_group("Respuesta en el fluido")
## Coeficiente de arrastre lineal (1/s), aplicado al chasis sumergido.
## Actúa sobre la velocidad RELATIVA a `current_velocity`: una embarcación sin
## empuje converge hacia la corriente, no hacia cero.
@export var drag_linear: float = 1.6
## Coeficiente de arrastre cuadrático (1/m), término v².
## Se mantiene bajo por defecto: con 0.35 un bote que entra a 30 m/s recibiría
## ~315 m/s² de frenada y la simulación se volvería inestable. El editor puede
## subirlo para "agua densa" o bajarlo para lagos navegables.
@export var drag_quadratic: float = 0.05
## Multiplicador del arrastre LATERAL (costado). > 1 frena el derrape y permite
## girar limpio con el timón; 1.0 da un fluido isótropo.
@export var drag_lateral_multiplier: float = 2.2
## Multiplicador del arrastre VERTICAL. Evita que el chasis caiga como una
## piedra al hundirse; los flotadores 387 añaden su propio empuje aparte.
@export var drag_vertical_multiplier: float = 1.0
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
		"wave_direction": { "x": wave_direction.x, "y": wave_direction.y },
		"drag_linear": drag_linear,
		"drag_quadratic": drag_quadratic,
		"drag_lateral_multiplier": drag_lateral_multiplier,
		"drag_vertical_multiplier": drag_vertical_multiplier,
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
	var wd: Variant = d.get("wave_direction", null)
	if wd is Dictionary:
		wave_direction = Vector2(float(wd.get("x", wave_direction.x)), float(wd.get("y", wave_direction.y)))
	drag_linear = maxf(float(d.get("drag_linear", drag_linear)), 0.0)
	drag_quadratic = maxf(float(d.get("drag_quadratic", drag_quadratic)), 0.0)
	drag_lateral_multiplier = maxf(float(d.get("drag_lateral_multiplier", drag_lateral_multiplier)), 0.0)
	drag_vertical_multiplier = maxf(float(d.get("drag_vertical_multiplier", drag_vertical_multiplier)), 0.0)
	var cv: Variant = d.get("current_velocity", null)
	if cv is Dictionary:
		current_velocity = Vector3(
			float(cv.get("x", 0.0)), float(cv.get("y", 0.0)), float(cv.get("z", 0.0))
		)
