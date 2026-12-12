class_name PadMath
extends RefCounted
## Pure helper functions of the gamepad path (dead zone, tool cycle, focus).
## Split out of [BuildPad] so the input class stays under 300 lines.

## Dead zone for all stick axes.
const DEADZONE := 0.2


## Raw value with dead zone; the sign is kept.
static func axis_value(raw: float) -> float:
	if absf(raw) <= DEADZONE:
		return 0.0
	return signf(raw) * (absf(raw) - DEADZONE) / (1.0 - DEADZONE)


## Window coordinate from a viewport coordinate; headless has no real window.
static func to_window(p: Vector2, visible_size: Vector2) -> Vector2:
	if DisplayServer.get_name() == "headless":
		return p
	var window := Vector2(DisplayServer.window_get_size())
	if window.x <= 0.0 or window.y <= 0.0 or visible_size.x <= 0.0 or visible_size.y <= 0.0:
		return p
	return p * window / visible_size


## Next enabled tool ID from BuildDock.TOOLS.
static func next_tool(current: StringName, step: int, disabled: Dictionary) -> StringName:
	var ids := tool_ids()
	if ids.is_empty():
		return current
	var at := ids.find(current)
	if at < 0:
		at = 0
	for i: int in ids.size():
		at = (at + step + ids.size()) % ids.size()
		var id := ids[at]
		if not bool(disabled.get(id, false)):
			return id
	return current


static func tool_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for t: Array in BuildDock.TOOLS:
		ids.append(t[0] as StringName)
	return ids


## Focuses the first visible, enabled button of a dialog.
static func focus_first(root: Control) -> void:
	if root == null:
		return
	var list := focus_list(root)
	if list.is_empty():
		return
	for b: Button in list:
		b.focus_mode = Control.FOCUS_ALL
	list[0].grab_focus()


static func focus_list(root: Node) -> Array[Button]:
	var out: Array[Button] = []
	if root is Button and root.is_visible_in_tree() and not (root as Button).disabled:
		out.append(root)
	for c: Node in root.get_children():
		for b: Button in focus_list(c):
			out.append(b)
	return out
