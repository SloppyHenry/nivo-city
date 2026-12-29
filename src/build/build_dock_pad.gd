class_name BuildDockPad
extends RefCounted
## Gamepad on the map editor frame ([BuildDock]). [method button] is asked by [BuildPad]
## before its own buttons: Start opens the "Karte" menu (the popup itself follows D-pad,
## A and B through the ui_* actions), D-pad down enters the context bar or the
## properties, B closes the properties, L3 folds the overview map.
## Inside a bar [method capture] takes D-pad, A and B before the GUI (a focused number
## field would keep them): ←/→ go from control to control, ↑/↓ change a slider or number
## field, step a dropdown or go a row up or down, A presses or opens a dropdown, B leaves.
## The current control gets the GUI focus too (bars show its name) and a frame around it.

const HINT := "←/→: wählen · ↑/↓: Wert ändern · A: nehmen · B: zurück zur Karte"


static func button(dock: BuildDock, index: JoyButton) -> bool:
	if (
		dock.map_popup().visible
		or (dock.views_menu != null and dock.views_menu.get_popup().visible)
	):
		return true  # the popup moves with the D-pad, A takes, B closes (ui_* actions)
	match index:
		JOY_BUTTON_START:
			dock.open_map_menu()
		JOY_BUTTON_LEFT_STICK:
			dock.toggle_minimap()
		JOY_BUTTON_DPAD_DOWN:
			return dock.pad_focus == null and enter(dock)
		JOY_BUTTON_B:
			if dock.pad_focus != null:
				leave(dock)
			elif not dock.close_side():
				return false
		_:
			return false
	return true


## Pad buttons while a bar holds the pad; true if used up (before the GUI sees them).
static func capture(dock: BuildDock, event: InputEvent) -> bool:
	var joy := event as InputEventJoypadButton
	if joy == null or dock.pad_focus == null or not dock.pad_focus.is_visible_in_tree():
		return false
	if (
		joy.button_index
		not in [
			JOY_BUTTON_DPAD_LEFT,
			JOY_BUTTON_DPAD_RIGHT,
			JOY_BUTTON_DPAD_UP,
			JOY_BUTTON_DPAD_DOWN,
			JOY_BUTTON_A,
			JOY_BUTTON_B
		]
	):
		return false
	if not joy.pressed:
		return false  # releases go on: [BuildPad] tracks which buttons are held
	if joy.button_index == JOY_BUTTON_A:
		ate_a(dock)
	_press(dock, joy.button_index)
	return true


static func _press(dock: BuildDock, index: JoyButton) -> void:
	var list := items(dock.pad_focus)
	if list.is_empty():
		leave(dock)
		return
	var cur := current(dock, list)
	match index:
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			var step := -1 if index == JOY_BUTTON_DPAD_LEFT else 1
			_go(dock, list[posmod(list.find(cur) + step, list.size())])
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			var dir := -1 if index == JOY_BUTTON_DPAD_UP else 1
			if not PadControls.change(cur, -dir):
				_go(dock, PadControls.row_neighbour(list, cur, dir))
		JOY_BUTTON_A:
			PadControls.activate(cur)
		JOY_BUTTON_B:
			leave(dock)


## Marks that the pad pressed a control itself on A: its release must not reach the GUI,
## or ui_accept presses the focused control a second time.
static func ate_a(dock: BuildDock) -> void:
	dock.set_meta(&"pad_ate_a", true)


## True once for the A release after [method ate_a]; it then skips the GUI.
static func eats_release(dock: BuildDock, event: InputEvent) -> bool:
	var joy := event as InputEventJoypadButton
	if joy == null or joy.button_index != JOY_BUTTON_A:
		return false
	if joy.pressed:
		dock.remove_meta(&"pad_ate_a")  # a new press: an older mark must not eat its release
		return false
	if not dock.get_meta(&"pad_ate_a", false):
		return false
	dock.remove_meta(&"pad_ate_a")
	return true


## Puts the pad into the context bar (or the open properties); false without controls.
static func enter(dock: BuildDock) -> bool:
	var target: Control = null
	if dock.context.visible:
		target = dock.context
	elif dock.shop != null and dock.shop.visible:
		target = dock.shop
	elif dock.props.visible:
		target = dock.props
	if target == null or items(target).is_empty():
		return false
	dock.pad_focus = target
	_go(dock, items(target)[0])
	dock.set_status(HINT)
	return true


static func leave(dock: BuildDock) -> void:
	var owner := dock.get_viewport().gui_get_focus_owner()
	if owner != null and dock.pad_focus != null and dock.pad_focus.is_ancestor_of(owner):
		owner.release_focus()
	dock.pad_focus = null
	dock.pad_item = null


## Controls the pad can use inside [param root], in reading order.
static func items(root: Control) -> Array[Control]:
	var out: Array[Control] = []
	for n: Node in root.find_children("*", "Control", true, false):
		var c := n as Control
		if PadControls.usable(c):
			out.append(c)
	return out


## The control the pad stands on (stays valid when a bar rebuilds its buttons).
static func current(dock: BuildDock, list: Array[Control]) -> Control:
	if dock.pad_item != null and is_instance_valid(dock.pad_item) and dock.pad_item in list:
		return dock.pad_item
	var owner := dock.get_viewport().gui_get_focus_owner()
	for c: Control in list:
		if owner != null and (c == owner or c.is_ancestor_of(owner)):
			return c
	# The bar was rebuilt: the control at the same place takes over.
	return list[clampi(int(dock.get_meta(&"pad_index", 0)), 0, list.size() - 1)]


static func _go(dock: BuildDock, c: Control) -> void:
	dock.pad_item = c
	dock.set_meta(&"pad_index", items(dock.pad_focus).find(c))
	BuildDockFrame.pad_ring(dock)
	PadControls.focus(c)
