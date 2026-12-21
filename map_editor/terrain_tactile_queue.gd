## terrain_tactile_queue.gd
## Cola de retraso táctil para pinceles de escultura Voxel y pintado de biomas.
## Muestra marcadores 3D temporales antes de aplicar cada dab para mejorar
## la retroalimentación visual del trazo en el editor de terreno.

class_name TerrainTactileQueue
extends RefCounted

const BASE_DELAY_MS: int = 420
const STEP_DELAY_MS: int = 95

var queue: Array[Dictionary] = []
var _last_ready_ms: int = 0

func is_empty() -> bool:
	return queue.is_empty()

func enqueue(item: Dictionary, color: Color, world_root: Node3D) -> void:
	var now_ms := Time.get_ticks_msec()
	var ready_ms: int = maxi(now_ms + BASE_DELAY_MS, _last_ready_ms + STEP_DELAY_MS)
	_last_ready_ms = ready_ms
	item["ready_msec"] = ready_ms
	if world_root != null:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		var r: float = float(item.get("radius", 6.0))
		cyl.top_radius = r
		cyl.bottom_radius = r
		cyl.height = 0.08
		cyl.radial_segments = 24
		mi.mesh = cyl
		mi.position = Vector3(item["pos"]) + Vector3(0.0, 0.14, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color.r, color.g, color.b, 0.40)
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = mat
		world_root.add_child(mi)
		item["marker"] = mi
	queue.append(item)

func free_marker(item: Dictionary) -> void:
	var m = item.get("marker")
	if m != null and is_instance_valid(m):
		if m.get_parent():
			m.get_parent().remove_child(m)
		m.free()

func clear() -> void:
	for item in queue:
		free_marker(item)
	queue.clear()
	_last_ready_ms = 0

func flush(apply_cb: Callable) -> void:
	while not queue.is_empty():
		var item: Dictionary = queue.pop_front()
		free_marker(item)
		apply_cb.call(item)

## Procesa los ítems cuyo temporizador ya venció.
## Devuelve true si se aplicó al menos un ítem en este frame.
func poll_due(apply_cb: Callable) -> bool:
	if queue.is_empty():
		return false
	var now_ms := Time.get_ticks_msec()
	var did_apply := false
	while not queue.is_empty() and now_ms >= int(queue[0]["ready_msec"]):
		var item: Dictionary = queue.pop_front()
		free_marker(item)
		apply_cb.call(item)
		did_apply = true
	return did_apply
