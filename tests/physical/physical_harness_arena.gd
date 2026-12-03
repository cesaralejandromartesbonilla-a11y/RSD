## physical_harness_arena.gd
## Controlador y gestor de la escena física de pruebas para el Arnés de Validación Empírica.
##
## Administra la pista recta calibrada con PhysicsMaterial (fricción estándar = 0.8),
## la zona objetivo GoalArea3D y la estación Dyno para pruebas estáticas.

class_name PhysicalHarnessArena
extends Node3D

const HarnessContracts = preload("res://tests/physical/harness_contracts.gd")
const GoalArea3DScript = preload("res://tests/physical/goal_area_3d.gd")
const DynoStationScript = preload("res://tests/physical/dyno_station.gd")

@export var track_length: float = 120.0
@export var track_width: float = 10.0
@export var goal_distance: float = 50.0
@export var standard_friction: float = 0.8

var track_body: StaticBody3D = null
var goal_area: Area3D = null
var dyno_station: Node3D = null

var dynamic_spawn_node: Node3D = null
var dyno_spawn_node: Node3D = null

func _ready() -> void:
	_gather_or_build_arena_elements()

func _gather_or_build_arena_elements() -> void:
	# 1. Pista y Fricción Física
	track_body = get_node_or_null("Track") as StaticBody3D
	if track_body == null:
		track_body = StaticBody3D.new()
		track_body.name = "Track"
		add_child(track_body)

	# Asignar PhysicsMaterial con fricción estandarizada = 0.8
	var pmat := track_body.physics_material_override
	if pmat == null:
		pmat = PhysicsMaterial.new()
		pmat.friction = standard_friction
		pmat.rough = true
		pmat.bounce = 0.0
		track_body.physics_material_override = pmat

	# Colisión de la pista (centrada longitudinalmente desde +10m hasta -110m)
	var track_col := track_body.get_node_or_null("TrackCollision") as CollisionShape3D
	if track_col == null:
		track_col = CollisionShape3D.new()
		track_col.name = "TrackCollision"
		track_body.add_child(track_col)
		var box := BoxShape3D.new()
		box.size = Vector3(track_width, 0.4, track_length)
		track_col.shape = box
		track_col.position = Vector3(0, -0.2, - (track_length * 0.5 - 10.0))

	# Barreras laterales (guardarraíles para evitar que vehículos salgan de pista)
	var barrier_l := track_body.get_node_or_null("BarrierLeftCol") as CollisionShape3D
	if barrier_l == null:
		var left_col := CollisionShape3D.new()
		left_col.name = "BarrierLeftCol"
		var b_box := BoxShape3D.new()
		b_box.size = Vector3(0.5, 1.2, track_length)
		left_col.shape = b_box
		left_col.position = Vector3(-(track_width * 0.5 + 0.25), 0.6, -(track_length * 0.5 - 10.0))
		track_body.add_child(left_col)

		var right_col := CollisionShape3D.new()
		right_col.name = "BarrierRightCol"
		right_col.shape = b_box
		right_col.position = Vector3((track_width * 0.5 + 0.25), 0.6, -(track_length * 0.5 - 10.0))
		track_body.add_child(right_col)

	# 2. Meta GoalArea3D
	goal_area = get_node_or_null("GoalArea") as Area3D
	if goal_area == null:
		goal_area = GoalArea3DScript.new()
		goal_area.name = "GoalArea"
		add_child(goal_area)

		var goal_col := CollisionShape3D.new()
		goal_col.name = "GoalCollision"
		var g_box := BoxShape3D.new()
		g_box.size = Vector3(track_width, 4.0, 2.0)
		goal_col.shape = g_box
		goal_area.add_child(goal_col)

	set_goal_distance(goal_distance)

	# 3. Estación Dyno
	dyno_station = get_node_or_null("DynoStation") as Node3D
	if dyno_station == null:
		dyno_station = DynoStationScript.new()
		dyno_station.name = "DynoStation"
		dyno_station.position = Vector3(track_width + 4.0, 0, 0)
		add_child(dyno_station)

	# 4. Puntos de Spawn
	dynamic_spawn_node = get_node_or_null("DynamicSpawnPoint") as Node3D
	if dynamic_spawn_node == null:
		dynamic_spawn_node = Node3D.new()
		dynamic_spawn_node.name = "DynamicSpawnPoint"
		dynamic_spawn_node.position = Vector3(0, 0.4, 0)
		add_child(dynamic_spawn_node)

	dyno_spawn_node = get_node_or_null("DynoSpawnPoint") as Node3D
	if dyno_spawn_node == null:
		dyno_spawn_node = Node3D.new()
		dyno_spawn_node.name = "DynoSpawnPoint"
		dyno_spawn_node.position = dyno_station.position + Vector3(0, 0.4, 0)
		add_child(dyno_spawn_node)

## Retorna la transformación de spawn apropiada según el tipo de prueba
func get_spawn_transform(test_type: HarnessContracts.TestType) -> Transform3D:
	if test_type == HarnessContracts.TestType.STATIC_GEAR_STRESS or test_type == HarnessContracts.TestType.STATIC_BALANCE_COG:
		if dyno_spawn_node != null:
			return dyno_spawn_node.global_transform if dyno_spawn_node.is_inside_tree() else dyno_spawn_node.transform
		return Transform3D(Basis.IDENTITY, Vector3(track_width + 4.0, 0.4, 0))
	else:
		if dynamic_spawn_node != null:
			return dynamic_spawn_node.global_transform if dynamic_spawn_node.is_inside_tree() else dynamic_spawn_node.transform
		return Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 0))

## Configura la distancia de la meta desde el punto de inicio (Z = -dist)
func set_goal_distance(distance_m: float) -> void:
	goal_distance = distance_m
	if goal_area != null:
		goal_area.position = Vector3(0, 1.5, -distance_m)

## Reinicia los sensores de la arena para la siguiente prueba
func reset_arena() -> void:
	if goal_area != null and goal_area.has_method("reset_sensor"):
		goal_area.call("reset_sensor")
	if dyno_station != null and dyno_station.has_method("release_vehicle"):
		dyno_station.call("release_vehicle")

## Arma el sensor de meta para un vehículo específico
func arm_goal_for_vehicle(target: Node3D) -> void:
	if goal_area != null and goal_area.has_method("arm"):
		goal_area.call("arm", target)
