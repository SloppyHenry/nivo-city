class_name PadMath
extends RefCounted
## B6-D: reine Hilfsfunktionen des Gamepad-Pfads (Totzone, Werkzeug-Zyklus, Fokus).
## Aus [BuildPad] ausgelagert, damit die Eingabeklasse unter 300 Zeilen bleibt.

## Totzone für alle Stick-Achsen.
const DEADZONE := 0.2


## Rohwert mit Totzone; Vorzeichen bleibt erhalten.
static func axis_value(raw: float) -> float:
	if absf(raw) <= DEADZONE:
		return 0.0
	return signf(raw) * (absf(raw) - DEADZONE) / (1.0 - DEADZONE)


## Fensterkoordinate aus Viewport-Koordinate; headless meldet die Fenstergröße 0.
static func to_window(p: Vector2, visible_size: Vector2) -> Vector2:
	var window := Vector2(DisplayServer.window_get_size())
	if window.x <= 0.0 or window.y <= 0.0 or visible_size.x <= 0.0 or visible_size.y <= 0.0:
		return p
	return p * window / visible_size


## Nächste nicht deaktivierte Werkzeugkennung aus BuildDock.TOOLS.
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


## Erste sichtbare, aktivierte Taste eines Dialogs fokussieren.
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
