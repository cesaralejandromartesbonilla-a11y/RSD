## drive_backend.gd
## Contrato base para backends de conducción en RSD (Simulación / Arcade).
## Permite intercambiar el motor de locomoción del vehículo (cadenas de joints
## vs cuerpo único con raycast estilo Trailmakers) sin duplicar Input, RPM,
## audio, consumo de combustible, superficie ni telemetría en DriveController.

class_name DriveBackend
extends RefCounted

const InputSystem = preload("res://core/input_system.gd")

## Identificador corto del backend ("sim", "arcade", etc.).
func get_backend_id() -> String:
	return "base"

## Prepara límites/estado inicial de juntas o raycasts al iniciar.
func on_ready(_ctx: Dictionary) -> void:
	pass

## Aplica dirección y devuelve { "count": int, "first_deg": float, "display": String }.
func apply_steering(
	_steer_input: float,
	_steer_joints: Array[HingeJoint3D],
	_relay_steer_joints: Array[HingeJoint3D],
	_input_bus: InputSystem.InputBus,
	_cfg: Dictionary
) -> Dictionary:
	return { "count": 0, "first_deg": 0.0, "display": "🎯 Dir: Fija (0 ruedas)" }

## Aplica tracción, frenado y retransmisión a islas secundarias para el tick físico actual.
func apply_traction_and_brakes(_cmd: Dictionary) -> void:
	pass
