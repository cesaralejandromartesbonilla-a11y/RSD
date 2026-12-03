## game_mode_manager.gd
## Gestiona el switch entre modo construcción y modo conducción.
## Conecta BuildMode ↔ VehicleSpawner y actualiza la cámara.
## Adjunta este script al nodo raíz "Main" de la escena.

class_name GameModeManager
extends Node3D

enum Mode { BUILD, DRIVE }

@export var build_mode_node:  Node3D       ## nodo con build_mode.gd
@export var vehicle_spawner:  Node3D       ## nodo con vehicle_spawner.gd
@export var camera:           Camera3D
@export var ui_mode_label:    Label        ## opcional, muestra "CONSTRUIR / CONDUCIR"

## Posición de spawn del vehículo (se puede cambiar desde el editor)
@export var spawn_position: Vector3 = Vector3(0, 0.5, 0)

const VehicleValidator = preload("res://core/vehicle_validator.gd")

var current_mode: Mode = Mode.BUILD
var _pending_drive_override: bool = false

func _ready() -> void:
	_apply_mode(Mode.BUILD)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_build_drive"):
		_toggle_mode()

func _toggle_mode() -> void:
	if current_mode == Mode.BUILD:
		_try_enter_drive()
	else:
		_enter_build()

# ─── Transición BUILD → DRIVE ───────────────────────────────────────────────
func _try_enter_drive() -> void:
	if not VehicleGraph.is_valid():
		_show_message("El vehículo necesita al menos una pieza.")
		return

	# Etapa previa a liberar el vehículo ("déjame fallar y repetir"):
	# Advertir al usuario pero permitir que las piezas sin eje se conviertan en islas y se desprendan
	var report: VehicleValidator.ValidationReport = VehicleValidator.validate(VehicleGraph)
	if report.has_blocking_issues():
		var parts_warn: Array[String] = []
		if not report.unmounted_gears.is_empty():
			parts_warn.append("%d engranaje(s)" % report.unmounted_gears.size())
		if not report.unmounted_wheels.is_empty():
			parts_warn.append("%d rueda(s)" % report.unmounted_wheels.size())
		if not report.loose_parts.is_empty():
			parts_warn.append("%d pieza(s) suelta(s)" % report.loose_parts.size())
		var summary: String = "⚠️ " + " y ".join(parts_warn) + " sin eje: se desprenderán al conducir"
		_show_message(summary)

	_pending_drive_override = false

	# Ocultar el grid de construcción
	if build_mode_node:
		build_mode_node.visible = false

	# Instanciar física
	var spawner := vehicle_spawner as VehicleSpawner
	if spawner == null:
		push_error("GameModeManager: vehicle_spawner no tiene script VehicleSpawner")
		return

	var ok := spawner.spawn_from_graph(VehicleGraph, spawn_position)
	if not ok:
		build_mode_node.visible = true
		return

	# Seguir al vehículo con la cámara
	if camera and spawner.vehicle_root:
		_attach_camera_to(spawner.vehicle_root)

	_apply_mode(Mode.DRIVE)

# ─── Transición DRIVE → BUILD ───────────────────────────────────────────────
func _enter_build() -> void:
	_pending_drive_override = false
	var spawner := vehicle_spawner as VehicleSpawner
	if spawner:
		spawner.despawn()

	# Restaurar cámara de construcción
	if camera:
		_detach_camera()

	if build_mode_node:
		build_mode_node.visible = true

	_apply_mode(Mode.BUILD)

# ─── Aplicar estado visual del modo ────────────────────────────────────────
func _apply_mode(mode: Mode) -> void:
	current_mode = mode
	if ui_mode_label:
		ui_mode_label.text = "🔨 CONSTRUIR [Espacio]" if mode == Mode.BUILD \
		                   else "🚗 CONDUCIR  [Espacio]"
	# Capturar/liberar el ratón
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if mode == Mode.BUILD \
	                 else Input.MOUSE_MODE_CAPTURED

# ─── Cámara ────────────────────────────────────────────────────────────────
var _cam_follow_target: Node3D = null
var _cam_offset: Vector3 = Vector3(0, 4, 8)

func _attach_camera_to(target: Node3D) -> void:
	_cam_follow_target = target
	set_process(true)

func _detach_camera() -> void:
	_cam_follow_target = null
	# Restaurar posición original de construcción
	if camera:
		camera.transform = Transform3D(
			Basis(Vector3(1,0,0), Vector3(0,0.707,-0.707), Vector3(0,0.707,0.707)),
			Vector3(0, 8, 8)
		)
	set_process(false)

func _process(_delta: float) -> void:
	if _cam_follow_target == null or camera == null:
		return
	var target_pos := _cam_follow_target.global_position + _cam_offset
	camera.global_position = camera.global_position.lerp(target_pos, 0.1)
	camera.look_at(_cam_follow_target.global_position + Vector3(0, 1, 0), Vector3.UP)

func _show_message(msg: String) -> void:
	if ui_mode_label:
		ui_mode_label.text = msg
	print("[GameModeManager] ", msg)
