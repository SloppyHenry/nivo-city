class_name PadHud
extends Node
## Gamepad layer of the HUD windows (docs/concepts/CONTROLLER.md): in the city the D-pad opens
## them; while one is open the pad belongs to it and its presses become the keys the window
## already understands. The key events carry [constant PadDevice.SYNTH_DEVICE], so the prompts
## stay on the pad. Display only: the windows keep their keyboard code.

## Names of the face buttons A, B, X, Y (Xbox terms).
const FACE: PackedStringArray = ["A", "B", "X", "Y"]

## Windows and their bindings, filled by [method add_window].
var _windows: Array[Dictionary] = []
var _chat: ChatPanel = null


func _init() -> void:
	name = "PadHud"


## Registers [param window], opened with [param open_button] (pad) or [param key], with the
## pad buttons inside it ([param keys]: button -> key) and its card hints
## ([param hints]: key token -> pad button in Xbox names, for [HudCard]).
func add_window(
	window: Control, key: Key, open_button: JoyButton, keys: Dictionary, hints := {}
) -> void:
	_windows.append({"window": window, "key": key, "open": open_button, "keys": keys})
	var card := window as HudCard
	if card != null:
		card.pad_key = PadHud.button_name(open_button)
		card.pad_keys = hints
		card.pad_digits = keys.has(JOY_BUTTON_DPAD_LEFT) and keys[JOY_BUTTON_DPAD_LEFT] == KEY_1


## The chat (multiplayer): while typing the pad belongs to its keyboard.
func set_chat(chat: ChatPanel) -> void:
	_chat = chat


## Short prompt name of [param button] in Xbox terms ("A", "RB", "→").
static func button_name(button: JoyButton) -> String:
	match button:
		JOY_BUTTON_DPAD_LEFT:
			return "←"
		JOY_BUTTON_DPAD_RIGHT:
			return "→"
		JOY_BUTTON_DPAD_UP:
			return "↑"
		JOY_BUTTON_DPAD_DOWN:
			return "↓"
		JOY_BUTTON_LEFT_SHOULDER:
			return "LB"
		JOY_BUTTON_RIGHT_SHOULDER:
			return "RB"
	return FACE[button] if button <= JOY_BUTTON_Y else ""


## The key for pad [param button] with [param open] (a window entry or {} for the city).
static func key_for(button: JoyButton, open: Dictionary, windows: Array[Dictionary]) -> int:
	if open.is_empty():
		for entry: Dictionary in windows:
			if entry["open"] == button:
				return entry["key"]
		return KEY_NONE
	if open["keys"].has(button):
		return open["keys"][button]
	if button == JOY_BUTTON_B or button == open["open"]:
		return open["key"]
	return KEY_NONE


func _input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed:
		return
	var open := _open_window()
	if open.is_empty() and MouseCapture.blocked(get_tree()):
		return
	if _chat != null and _chat.is_typing():
		return
	var job := PadBinds.logical(button.button_index) as JoyButton
	if not open.is_empty() and not _may_close(open, job):
		get_viewport().set_input_as_handled()
		return
	var key := key_for(job, open, _windows)
	if key == KEY_NONE:
		# While a window is open the D-pad and B stay with it (no chat, no world).
		if not open.is_empty() and _stays_in_window(job):
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	press(key)


## Sends a press and release of [param key] marked as coming from the pad.
static func press(key: int) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.device = PadDevice.SYNTH_DEVICE
		event.keycode = key as Key
		event.physical_keycode = key as Key
		event.pressed = down
		Input.parse_input_event(event)


func _open_window() -> Dictionary:
	for entry: Dictionary in _windows:
		var window: Control = entry["window"]
		if is_instance_valid(window) and window.is_visible_in_tree():
			return entry
	return {}


## A finished counter round only closes with its own "next round" key.
func _may_close(open: Dictionary, button: JoyButton) -> bool:
	var window: Control = open["window"]
	if button != JOY_BUTTON_B or not window.has_method(&"is_running"):
		return true
	return bool(window.call(&"is_running"))


static func _stays_in_window(button: JoyButton) -> bool:
	var dpad := button >= JOY_BUTTON_DPAD_UP and button <= JOY_BUTTON_DPAD_RIGHT
	return dpad or button == JOY_BUTTON_B
