class_name BuildDockPad
extends RefCounted
## Gamepad on the map editor frame ([BuildDock]), asked by [BuildPad] before its own
## buttons: Start opens the "Karte" menu (the popup itself follows D-pad, A and B through
## the ui_* actions), D-pad down enters the context bar or the properties (then D-pad
## moves, A presses, B leaves), B closes the properties, L3 folds the overview map.
## True if the button was used up.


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
			elif not dock.props.close():
				return false
		_:
			return false
	return true


## Puts the gamepad focus into the context bar (or the open properties); false without one.
static func enter(dock: BuildDock) -> bool:
	var target: Control = null
	if dock.context.visible:
		target = dock.context
	elif dock.props.visible:
		target = dock.props
	if target == null or PadMath.focus_list(target).is_empty():
		return false
	dock.pad_focus = target
	PadMath.focus_first(target)
	dock.set_status("Steuerkreuz: wählen · A: nehmen · B: zurück zur Karte")
	return true


static func leave(dock: BuildDock) -> void:
	var owner := dock.get_viewport().gui_get_focus_owner()
	if owner != null and dock.pad_focus != null and dock.pad_focus.is_ancestor_of(owner):
		owner.release_focus()
	dock.pad_focus = null
