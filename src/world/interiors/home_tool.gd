class_name HomeTool
extends RefCounted
## Base of one tool of the apartment editor ([HomeEditor] routes the input of the active
## tool here). Everything shared sits in [member ctx]; changes go up as actions.

var ctx: HomeEditorCtx


func _init(p_ctx: HomeEditorCtx) -> void:
	ctx = p_ctx


## Tool becomes active ([param item]: catalog key chosen with it, may be "").
func enter(_item: String) -> void:
	pass


func exit() -> void:
	pass


## A catalog card of this tool was chosen.
func choose(_key: String) -> void:
	pass


## A catalog card is under the pointer ("" = none).
func hover_item(_key: String) -> void:
	pass


func motion(_screen: Vector2) -> void:
	pass


func press(_screen: Vector2, _shift: bool, _alt: bool) -> void:
	pass


func release(_screen: Vector2) -> void:
	pass


func double_click(_screen: Vector2) -> void:
	pass


## Esc or right click: true if the tool used it (false: the editor goes on).
func cancel() -> bool:
	return false


## Tool keys (R, Entf, Strg+D …); true if used.
func key(_k: InputEventKey) -> bool:
	return false


## Mouse wheel with Ctrl; true if used (otherwise the camera zooms).
func ctrl_wheel(_step: int) -> bool:
	return false


## New server state arrived.
func refresh() -> void:
	pass


## Why the step under the pointer would be refused ("" = fine).
func reason() -> String:
	return ""


## Step for the status hint ([HomeEditorHelp]).
func step() -> StringName:
	return &"select"


## Cost of the step under the pointer (> 0) or refund (< 0) for the status line.
func cost() -> int:
	return 0


## Pieces in the own storage the step would place for free (0 = it is bought).
func stored() -> int:
	return 0


## Gamepad X (turn) and Y (sell); true if used.
func pad_turn() -> bool:
	return false


func pad_sell() -> bool:
	return false
