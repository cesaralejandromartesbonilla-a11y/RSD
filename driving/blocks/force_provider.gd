## force_provider.gd
## Contrato base para bloques que aplican fuerzas o pares al chasis en Arcade.
##
## Un ForceProvider es un objeto de runtime ligero, creado por BlockRegistry
## durante el spawn, que recibe un tick por frame desde DriveController.
##
## Reglas de diseño (Wave 0 — congeladas):
##   • NO conoce DriveController ni el backend. Recibe sólo lo que necesita.
##   • NO lee input directamente: usa el InputBus que se le inyecta.
##   • Devuelve telemetría opcional para HUD, pero no la dibuja.
##   • Todo estado mutable vive en la instancia, nunca en el PartConfig.

extends RefCounted

const PartConfig = preload("res://core/part_config.gd")
const InputSystem = preload("res://core/input_system.gd")

## Tipo de bloque que este provider implementa (PartType int).
var part_type: int = 0

## Configuración de origen: posición, dirección y rotación en la grid.
var config: PartConfig = null

## Chasis al que se aplican las fuerzas.
var chassis: RigidBody3D = null

## Posición local del bloque respecto al centro de masa del chasis, en metros.
var local_pos: Vector3 = Vector3.ZERO

## Basis local del bloque (dirección/rotación ya resueltas a ejes).
var local_basis: Basis = Basis.IDENTITY

## Bus de entrada compartido, inyectado por el spawner.
var input_bus: InputSystem.InputBus = null

## Nodos que los raycasts del provider deben ignorar (normalmente el chasis).
## BlockRegistry lo rellena con el chasis al construir el provider.
var collision_exceptions: Array[RID] = []

## Nodo visual opcional del bloque sobre el chasis (para animación/giro).
var visual_node: Node3D = null

# ─── Ciclo de vida ─────────────────────────────────────────────────────────

## Identificador estable para telemetría y tests.
func get_provider_id() -> String:
	return "base"

## Se llama una vez tras asignar chassis/config/local_pos/local_basis/input_bus.
func setup(_ctx: Dictionary) -> void:
	pass

## Tick de física. `state` es un diccionario de solo lectura con telemetría
## del vehículo (velocidad, up vector, grounded, throttle, steer, ...).
func apply(_delta: float, _state: Dictionary) -> void:
	pass

## Telemetría para HUD. Devuelve {} si el provider no reporta nada.
func get_telemetry() -> Dictionary:
	return {}

## Canal opcional de asistencia de dirección (1.0 = sin recorte).
## Sobrescrito por SteerSqueezerProvider (PartType 393) para escalar el ángulo
## máximo de giro a alta velocidad.
func get_steer_scale(_speed_mps: float) -> float:
	return 1.0

# ─── Utilidades compartidas ────────────────────────────────────────────────

## Dirección de empuje del bloque en espacio de mundo.
## `axis_local` es el eje de empuje en coordenadas locales del bloque;
## por convención +Y = arriba, -Z = adelante (igual que el vehículo).
func thrust_direction(axis_local: Vector3 = Vector3(0.0, 0.0, -1.0)) -> Vector3:
	if chassis == null:
		return Vector3.ZERO
	return (chassis.global_transform.basis * local_basis * axis_local).normalized()

## Velocidad lineal del punto donde está montado el bloque, en mundo.
func point_velocity() -> Vector3:
	if chassis == null:
		return Vector3.ZERO
	var world_pos: Vector3 = chassis.global_transform * local_pos
	return chassis.linear_velocity + chassis.angular_velocity.cross(world_pos - chassis.global_position)

## Aplica una fuerza en el punto de montaje del bloque (no en el CM).
func apply_force_at_mount(world_force: Vector3) -> void:
	if chassis == null or not chassis.is_inside_tree():
		return
	if world_force.length_squared() < 0.0001:
		return
	var world_pos: Vector3 = chassis.global_transform * local_pos
	chassis.apply_force(world_force, world_pos - chassis.global_position)

## Aplica un par puro al chasis.
func apply_torque(world_torque: Vector3) -> void:
	if chassis == null or not chassis.is_inside_tree():
		return
	if world_torque.length_squared() < 0.0001:
		return
	chassis.apply_torque(world_torque)

## Raycast desde el punto de montaje en `world_dir`, excluyendo el propio
## vehículo. Devuelve el diccionario del hit, o {} si no hubo impacto.
## `world_dir` se normaliza; `max_dist` va en metros.
func raycast_mount(world_dir: Vector3, max_dist: float) -> Dictionary:
	if chassis == null or not chassis.is_inside_tree():
		return {}
	var dir := world_dir.normalized()
	if dir.length_squared() < 0.5 or max_dist <= 0.0:
		return {}
	var space: PhysicsDirectSpaceState3D = chassis.get_world_3d().direct_space_state
	if space == null:
		return {}
	var from: Vector3 = chassis.global_transform * local_pos
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * max_dist)
	query.exclude = collision_exceptions
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space.intersect_ray(query)
