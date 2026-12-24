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
## Water tool (rivers, lakes); hooks itself into the dock and the scene ([BuildWiring]).
var water := BuildWater.new()
## Subway tool: stations, tracks, exits, lines (key L).
var metro := BuildMetro.new()
## Demolish tool for everything on the map (rail "Abreißen", key X).
var demolish := BuildDemolish.new()
## Map border: far scenery, soft border, terrain step of the map settings.
var edge := BuildEdge.new()
## Views over terrain and streets ([BuildViews]); V / Shift+V, Esc stops a traffic run.
var views := BuildViews.new()
var cam: BuildCamera
var play: Callable
## Umschalt+B: test run under the camera ([method BuildWiring.play_here]).
var play_here: Callable
var to_build: Callable
var check: Callable
var undo: Callable
var redo: Callable
var plan: Callable
var overlay: Callable
var save: Callable
## Digit keys: chooses the n-th tool of the rail (0-based); true if it exists.
var choose_tool: Callable
## Esc: closes the properties panel; true if it was open.
var close_props: Callable
## Esc with nothing left to cancel: back to "Auswählen"; true if another tool was active.
var leave_tool: Callable
var toggle_debug: Callable
var toggle_minimap: Callable
var daylight: Callable
var preview: Callable
## True while the editor preview runs.
var in_preview: Callable
## Tab in the preview: avatar ↔ bird's-eye view ([method BuildPreview.toggle]).
var preview_view: Callable
var overlay_on: bool = true
## Select tool: click picks a house or street ([BuildPick]); true if picked.
var pick: Callable
## F6 and Shift+F6 ([method MapLiveControls.key]); true if handled.
var live_key: Callable
## Underground view on/off (key O).
var underground: Callable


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
	return false


func _pad(event: InputEvent, mode: BuildSwitch.Mode) -> bool:
	return b6.handle_pad(event, mode)


func _key(key: InputEventKey, mode: BuildSwitch.Mode) -> bool:
	if _switch_key(key, mode) or (mode == BuildSwitch.Mode.BAUEN and views.key(key)):
		return true
	if mode != BuildSwitch.Mode.BAUEN:
		return false
	if live_key.is_valid() and live_key.call(key):
		return true
	if key.physical_keycode == KEY_P:
		check.call()
		return true
	return _frame_key(key) or _build_key(key)


## M (maps), F5 (preview), Esc and Tab in the preview, B (build/play); true if handled.
func _switch_key(key: InputEventKey, mode: BuildSwitch.Mode) -> bool:
	if key.physical_keycode == KEY_M and mode == BuildSwitch.Mode.BAUEN:
		if maps.handle_key(key):
			return true
	if key.physical_keycode == KEY_F5 and mode == BuildSwitch.Mode.BAUEN:
		preview.call()
		return true
	var previewing := (
		mode != BuildSwitch.Mode.BAUEN and in_preview.is_valid() and bool(in_preview.call())
	)
	if previewing and key.physical_keycode == KEY_ESCAPE:
		to_build.call()
		return true
	if previewing and key.physical_keycode == KEY_TAB and preview_view.is_valid():
		preview_view.call()
		return true
	if key.physical_keycode == KEY_B:
		if BuildSwitch.toggled(mode) == BuildSwitch.Mode.SPIELEN:
			(play_here if key.shift_pressed and play_here.is_valid() else play).call()
		else:
			to_build.call()
		return true
	return false


func _mouse(event: InputEvent) -> bool:
	if b6.panel != null and b6.panel.visible:
		return false
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).has_meta(&"b6_pad"):
		pointer.handle(event)
		water.input(event)
		metro.input(event)
		demolish.input(event)
		if b6.handle_input(event):
			return true
	if event is InputEventMouseButton and (event as InputEventMouseButton).has_meta(&"b6_pad"):
		if _tools(event):
			return true
	if (event as InputEvent).has_meta(&"b6_pad"):
		return false
	pointer.handle(event)
	if _tools(event) or (pick.is_valid() and pick.call(event)):
		return true
	cam.handle_input(event)
	return false


## The active tool: first its actions ([ToolKeys]), then clicks and pointer movement.
func _tools(event: InputEvent) -> bool:
	var action := ToolKeys.action(event)
	if not action.is_empty() and act(action[0] as StringName, int(action[1])):
		return true
	return (
		b6.handle_input(event)
		or roads.input(event)
		or houses.input(event)
		or terrain.input(event)
		or water.input(event)
		or metro.input(event)
		or demolish.input(event)
	)


## Hands tool action [param name] of [ToolKeys] to the active tool; true if it used it.
func act(name: StringName, arg: int = 0) -> bool:
	return (
		(roads.active and roads.act(name, arg))
		or (houses.active and houses.act(name, arg))
		or (terrain.active and terrain.act(name, arg))
		or (water.active and water.act(name, arg))
		or (metro.active and metro.act(name, arg))
		or (demolish.active and demolish.act(name, arg))
		or b6.areas.act(name, arg)
	)


## Esc and gamepad B, the same for every tool: cancel what is being drawn, else close the
## properties, else go back to "Auswählen". True if there was something to do.
func cancel_step() -> bool:
	if act(&"cancel"):
		return true
	if close_props.is_valid() and close_props.call():
		return true
	return leave_tool.is_valid() and leave_tool.call()


## Digits 1…0 (tool of the rail), L (subway), X (demolish), F3 (frame rate), U (overview map), T (day
## light), Esc ([method cancel_step]); true if handled. Shift+digit stays with the tools.
func _frame_key(key: InputEventKey) -> bool:
	var code := key.physical_keycode
	var plain := not (key.ctrl_pressed or key.meta_pressed or key.alt_pressed or key.shift_pressed)
	if code >= KEY_0 and code <= KEY_9 and plain and choose_tool.is_valid():
		return choose_tool.call((code - KEY_0 + 9) % 10)
	var cb: Callable
	match code:
		KEY_F3:
			cb = toggle_debug
		KEY_U:
			cb = toggle_minimap if plain else Callable()
		KEY_T:
			cb = daylight if plain else Callable()
		KEY_L:
			cb = metro.choose if plain else Callable()
		KEY_X:
			cb = demolish.choose if plain else Callable()
		KEY_O:
			cb = underground if plain else Callable()
		KEY_ESCAPE:
			return cancel_step()
	if not cb.is_valid():
		return false
	cb.call()
	return true


## Tab, G, I, Ctrl+Z/Y/S; true if handled.
func _build_key(key: InputEventKey) -> bool:
	var ctrl := key.ctrl_pressed or key.meta_pressed
	match key.physical_keycode:
		KEY_TAB:
			plan.call()
		KEY_G:
			overlay_on = not overlay_on
			overlay.call(overlay_on)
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
