## block_registry.gd
## Registro central de ForceProviders por PartType.
##
## Es el ÚNICO punto de acoplamiento entre los tracks paralelos y el spawner.
## Cada track (propulsion, lift, aero, control, logic) registra sus bloques aquí
## y NUNCA edita los archivos centrales (part_enums, part_data, spawners).
##
## Uso desde el spawner:
##     var providers := BlockRegistry.build_for(configs, chassis, centroid, micro_cell_size, input_bus)
##     BlockRegistry.setup_all(providers, ctx)

extends RefCounted

const PartConfig = preload("res://core/part_config.gd")
const PartData = preload("res://core/part_data.gd")
const InputSystem = preload("res://core/input_system.gd")
const ForceProvider = preload("res://driving/blocks/force_provider.gd")

# ─── Tabla de registro ─────────────────────────────────────────────────────
## part_type (int) → script del provider (GDScript con extends ForceProvider).
## Se puebla con register() desde cada módulo de track.
static var _providers: Dictionary = {}
static var _initialized: bool = false

## Registra un provider para un PartType. Idempotente por tipo.
static func register(p_part_type: int, script_path: String) -> void:
	if _providers.has(p_part_type):
		push_warning("BlockRegistry: PartType %d ya registrado; se ignora '%s'" % [p_part_type, script_path])
		return
	var scr = load(script_path)
	if scr == null:
		push_error("BlockRegistry: no se pudo cargar '%s' para PartType %d" % [script_path, p_part_type])
		return
	_providers[p_part_type] = scr

## ¿Este PartType tiene un provider registrado?
static func has_provider(p_part_type: int) -> bool:
	_ensure_initialized()
	return _providers.has(p_part_type)

## Lista de PartTypes con provider (útil para tests y HUD de depuración).
static func registered_types() -> Array[int]:
	_ensure_initialized()
	var out: Array[int] = []
	for k in _providers.keys():
		out.append(int(k))
	out.sort()
	return out

# ─── Construcción ──────────────────────────────────────────────────────────

## Crea una instancia de provider por cada PartConfig que tenga registro.
## Devuelve un Array de ForceProvider ya configurados (sin setup()).
static func build_for(
	configs: Array,
	chassis: RigidBody3D,
	centroid: Vector3,
	micro_cell_size: float,
	input_bus: InputSystem.InputBus = null
) -> Array:
	_ensure_initialized()
	var out: Array = []
	if chassis == null:
		return out

	for raw in configs:
		var c := raw as PartConfig
		if c == null:
			continue
		if not _providers.has(c.part_type):
			continue

		var scr = _providers[c.part_type]
		var prov = scr.new()
		if not (prov is ForceProvider):
			push_error("BlockRegistry: provider de PartType %d no extiende ForceProvider" % c.part_type)
			continue

		prov.part_type = c.part_type
		prov.config = c
		prov.chassis = chassis
		prov.local_pos = (Vector3(c.position) - centroid) * micro_cell_size
		prov.local_basis = _resolve_basis(c)
		prov.input_bus = input_bus
		prov.collision_exceptions = _collect_exceptions(chassis)
		prov.visual_node = _find_visual_for(chassis, c)
		out.append(prov)

	return out

static func _find_visual_for(chassis: RigidBody3D, cfg: PartConfig) -> Node3D:
	if chassis == null or cfg == null:
		return null
	for child in chassis.get_children():
		if child is Node3D and child.has_meta("part_config"):
			var mc := child.get_meta("part_config") as PartConfig
			if mc != null and mc.position == cfg.position and mc.part_type == cfg.part_type:
				return child as Node3D
	return null

## RIDs que los raycasts de los providers deben ignorar: el chasis y todos
## sus hijos físicos (ruedas visuales no, pero sí colliders anidados).
static func _collect_exceptions(chassis: RigidBody3D) -> Array[RID]:
	var out: Array[RID] = []
	if chassis == null or not chassis.is_inside_tree():
		return out
	out.append(chassis.get_rid())
	for child in chassis.get_children():
		if child is CollisionObject3D:
			out.append((child as CollisionObject3D).get_rid())
	return out

## Llama setup() en todos los providers con un contexto compartido.
static func setup_all(providers: Array, ctx: Dictionary) -> void:
	for p in providers:
		if p is ForceProvider:
			p.setup(ctx)

## Tick de física: aplica todos los providers.
static func tick_all(providers: Array, delta: float, state: Dictionary) -> void:
	for p in providers:
		if p is ForceProvider:
			p.apply(delta, state)

## Telemetría agregada por provider_id. Los ids repetidos se prefijan con índice.
static func collect_telemetry(providers: Array) -> Dictionary:
	var out: Dictionary = {}
	for i in providers.size():
		var p = providers[i]
		if not (p is ForceProvider):
			continue
		var t: Dictionary = p.get_telemetry()
		if t.is_empty():
			continue
		var key: String = p.get_provider_id()
		if out.has(key):
			key = "%s_%d" % [key, i]
		out[key] = t
	return out

# ─── Internos ──────────────────────────────────────────────────────────────

## Convierte (direction, rotation) del PartConfig en una Basis local estable.
## Se apoya en la misma convención de ejes que PartConfig.get_orientation_basis.
static func _resolve_basis(c: PartConfig) -> Basis:
	var vecs: Array = PartConfig.get_orientation_basis(c.direction, c.rotation)
	# vecs = [right, up, fwd] como Vector3i en espacio de grid.
	var right := Vector3(vecs[0])
	var up := Vector3(vecs[1])
	var fwd := Vector3(vecs[2])
	return Basis(right, up, fwd).orthonormalized()

## Carga perezosa de los módulos de track. Cada módulo llama a register().
static func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_load_track("res://driving/blocks/propulsion/propulsion_blocks.gd")
	_load_track("res://driving/blocks/lift/lift_blocks.gd")
	_load_track("res://driving/blocks/aero/aero_blocks.gd")
	_load_track("res://driving/blocks/control/control_blocks.gd")
	_load_track("res://driving/blocks/logic/logic_blocks.gd")

static func _load_track(path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var scr = load(path)
	if scr == null:
		push_warning("BlockRegistry: track no cargable '%s'" % path)
		return
	# Cada módulo de track expone register_blocks() como método estático.
	# Un GDScript no expone has_method() de forma fiable, así que se consulta
	# su tabla de métodos.
	if not _has_static(scr, "register_blocks"):
		push_warning("BlockRegistry: '%s' no expone register_blocks()" % path)
		return
	scr.register_blocks()

## ¿El script declara un método con ese nombre?
static func _has_static(scr: Script, method_name: String) -> bool:
	var methods: Array = scr.get_script_method_list()
	for m in methods:
		if str(m.get("name", "")) == method_name:
			return true
	return false
