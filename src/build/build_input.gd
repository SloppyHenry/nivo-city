class_name BuildInput
extends RefCounted
## Dispatches keyboard and mouse in build mode. Split out of [BuildMode] so
## the mode stays small; all callbacks are passed in as properties.

var maps: MapBuildBridge
var b6: BuildB6Wiring
var pointer: BuildPointer
var roads: BuildRoads
var houses: BuildHouses
var terrain: BuildTerrain
var water: BuildWater
var cam: BuildCamera
var play: Callable
var to_build: Callable
var check: Callable
var undo: Callable
var redo: Callable
var plan: Callable
var areas: Callable
var overlay: Callable
var save: Callable
var fold: Callable
var preview: Callable
## In the preview: left click (screen position) puts a figure; true if handled.
var preview_click: Callable
## True while the editor preview runs.
var in_preview: Callable
## True while the player is in bird view (Esc there leaves the preview).
var bird_view: Callable
var overlay_on: bool = true
## Select tool: click picks a house or street ([BuildPick]); true if picked.
var pick: Callable
## Screen position of the last left-button press in preview (to separate click from drag).
var _preview_press_pos := Vector2(-1.0, -1.0)
const PREVIEW_CLICK_SLOP := 6.0


## Incoming event; true if the build mode consumed it.
func handle(event: InputEvent, mode: BuildSwitch.Mode) -> bool:
	if event == null or cam == null:
		return false
	if _pad(event, mode):
		return true
	if _dispatch(event, mode):
		return true
	return false


func _dispatch(event: InputEvent, mode: BuildSwitch.Mode) -> bool:
	if b6.handle_key(event):
		return true
	if maps.blocking():
		maps.handle_key(event)
		return true
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and _key(key, mode):
		return true
	if mode == BuildSwitch.Mode.BAUEN:
		return _mouse(event)
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_preview_press_pos = mb.position
			return false
		if (
			_preview_press_pos.x >= 0.0
			and _preview_press_pos.distance_to(mb.position) <= PREVIEW_CLICK_SLOP
		):
			_preview_press_pos = Vector2(-1.0, -1.0)
			return preview_click.is_valid() and preview_click.call(mb.position)
		_preview_press_pos = Vector2(-1.0, -1.0)
	return false


func _pad(event: InputEvent, mode: BuildSwitch.Mode) -> bool:
	return b6.handle_pad(event, mode)


func _key(key: InputEventKey, mode: BuildSwitch.Mode) -> bool:
	if _switch_key(key, mode):
		return true
	if mode != BuildSwitch.Mode.BAUEN:
		return false
	if key.physical_keycode == KEY_P:
		check.call()
		return true
	return _build_key(key)


## M (maps), F5 (preview), Esc out of the preview, B (build/play); true if handled.
func _switch_key(key: InputEventKey, mode: BuildSwitch.Mode) -> bool:
	if key.physical_keycode == KEY_M and mode == BuildSwitch.Mode.BAUEN:
		if maps.handle_key(key):
			return true
	if key.physical_keycode == KEY_F5 and mode == BuildSwitch.Mode.BAUEN:
		preview.call()
		return true
	if (
		key.physical_keycode == KEY_ESCAPE
		and mode != BuildSwitch.Mode.BAUEN
		and in_preview.is_valid()
		and in_preview.call()
		and bird_view.is_valid()
		and bird_view.call()
	):
		to_build.call()
		return true
	if key.physical_keycode == KEY_B:
		if BuildSwitch.toggled(mode) == BuildSwitch.Mode.SPIELEN:
			play.call()
		else:
			to_build.call()
		return true
	return false


func _mouse(event: InputEvent) -> bool:
	if b6.panel != null and b6.panel.visible:
		return false
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).has_meta(&"b6_pad"):
		pointer.handle(event)
		if b6.handle_input(event):
			return true
	if event is InputEventMouseButton and (event as InputEventMouseButton).has_meta(&"b6_pad"):
		if (
			b6.handle_input(event)
			or roads.input(event)
			or houses.input(event)
			or terrain.input(event)
		):
			return true
	if (event as InputEvent).has_meta(&"b6_pad"):
		return false
	pointer.handle(event)
	if _tools(event) or (pick.is_valid() and pick.call(event)):
		return true
	cam.handle_input(event)
	return false


func _tools(event: InputEvent) -> bool:
	return (
		b6.handle_input(event)
		or roads.input(event)
		or houses.input(event)
		or terrain.input(event)
		or water.input(event)
	)


## Tab, G, V, Ctrl+Z/Y; true if handled.
func _build_key(key: InputEventKey) -> bool:
	var ctrl := key.ctrl_pressed or key.meta_pressed
	match key.physical_keycode:
		KEY_TAB:
			plan.call()
		KEY_G:
			overlay_on = not overlay_on
			overlay.call(overlay_on)
		KEY_V:
			areas.call()
		KEY_H:
			if ctrl:
				return false
			fold.call()
		KEY_I:
			if ctrl or not pick.is_valid():
				return false
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = true
			ev.position = cam.get_viewport().get_mouse_position()
			pick.call(ev)
		KEY_Z:
			if not ctrl:
				return false
			if key.shift_pressed:
				redo.call()
			else:
				undo.call()
		KEY_Y:
			if not ctrl:
				return false
			redo.call()
		KEY_S:
			if not ctrl or not save.is_valid():
				return false
			save.call()
		_:
			return false
	return true
