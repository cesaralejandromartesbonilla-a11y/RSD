## build_history.gd
## Pila de Deshacer / Rehacer (Alt+Z / Alt+Y) de BuildMode.

class_name BuildHistory
extends RefCounted

const MAX_UNDO_DEPTH: int = 50
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []

func _capture(graph: Node) -> Dictionary:
	return {
		"configs": graph.serialize_to_snapshot(),
		"wires": graph.get_input_wires(),
		"central": graph.get_central_module(),
	}

func _restore(graph: Node, entry: Variant) -> void:
	var configs_data: Array = entry if entry is Array else (entry as Dictionary).get("configs", [])
	graph.restore_from_snapshot(configs_data)
	if entry is Dictionary:
		var d := entry as Dictionary
		if d.has("wires"):
			graph.set_input_wires(d["wires"])
		if d.has("central") and d["central"] != null:
			graph.set_central_module(d["central"])

func push_state(graph: Node) -> void:
	if graph == null:
		return
	_undo_stack.append(_capture(graph))
	if _undo_stack.size() > MAX_UNDO_DEPTH:
		_undo_stack.pop_front()
	_redo_stack.clear()

func undo(graph: Node, clear_visuals: Callable) -> bool:
	if _undo_stack.is_empty() or graph == null:
		return false
	_redo_stack.append(_capture(graph))
	clear_visuals.call()
	_restore(graph, _undo_stack.pop_back())
	return true

func redo(graph: Node, clear_visuals: Callable) -> bool:
	if _redo_stack.is_empty() or graph == null:
		return false
	_undo_stack.append(_capture(graph))
	clear_visuals.call()
	_restore(graph, _redo_stack.pop_back())
	return true
