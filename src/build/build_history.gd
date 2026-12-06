class_name BuildHistory
extends RefCounted
## Build mode history (undo/redo) at the map data level.
## An entry holds the state before and after (see [MapState]); the caller
## applies the returned state. Pure, no nodes.

## The history changed (new entry, undo, redo).
signal changed

## Maximum number of remembered steps.
const MAX_ENTRIES := 200

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []


## Records a step; redo steps are dropped.
func record(label: String, before: Dictionary, after: Dictionary) -> void:
	_undo.append({"label": label, "before": before, "after": after})
	if _undo.size() > MAX_ENTRIES:
		_undo.pop_front()
	_redo.clear()
	changed.emit()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


## Label of the next undo step, otherwise "".
func undo_label() -> String:
	return "" if _undo.is_empty() else str(_undo[-1]["label"])


## Undoes the last step; returns the state before it, empty without a step.
func undo() -> Dictionary:
	if _undo.is_empty():
		return {}
	var e: Dictionary = _undo.pop_back()
	_redo.append(e)
	changed.emit()
	return e["before"]


## Redoes the last undone step; returns the state after it.
func redo() -> Dictionary:
	if _redo.is_empty():
		return {}
	var e: Dictionary = _redo.pop_back()
	_undo.append(e)
	changed.emit()
	return e["after"]


## Clears the history (e.g. after loading another map).
func clear() -> void:
	_undo.clear()
	_redo.clear()
	changed.emit()
