#==============================================================================
# Archivo: res://map_editor/terrain_undo_redo.gd
# Descripción: Historial autónomo unificado (Ctrl+Z / Ctrl+Y) para el editor
#              de terreno: escultura Voxel, nodos viales, vetas minerales y
#              estructuras colocables.
#==============================================================================
class_name TerrainUndoRedo
extends RefCounted

const MAX_HISTORY: int = 50

var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []

func push_action(label: String, undo_cb: Callable, redo_cb: Callable) -> void:
	_redo_stack.clear()
	_undo_stack.append({ "label": label, "undo": undo_cb, "redo": redo_cb })
	if _undo_stack.size() > MAX_HISTORY:
		_undo_stack.pop_front()

func undo() -> String:
	if _undo_stack.is_empty():
		return ""
	var action: Dictionary = _undo_stack.pop_back()
	var cb: Callable = action["undo"]
	if cb.is_valid():
		cb.call()
	_redo_stack.append(action)
	return str(action["label"])

func redo() -> String:
	if _redo_stack.is_empty():
		return ""
	var action: Dictionary = _redo_stack.pop_back()
	var cb: Callable = action["redo"]
	if cb.is_valid():
		cb.call()
	_undo_stack.append(action)
	return str(action["label"])

func can_undo() -> bool:
	return not _undo_stack.is_empty()

func can_redo() -> bool:
	return not _redo_stack.is_empty()

func get_undo_count() -> int:
	return _undo_stack.size()

func get_redo_count() -> int:
	return _redo_stack.size()

func clear() -> void:
	_undo_stack.clear()
	_redo_stack.clear()
