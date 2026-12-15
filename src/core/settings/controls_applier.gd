class_name ControlsApplier
extends RefCounted
## Applies the controls section: the stick dead zone of all stick actions and the button
## layout ([PadBinds]) on every action with a pad button.

## Actions driven by a stick axis.
const STICK_ACTIONS: Array[StringName] = [
	&"move_forward",
	&"move_back",
	&"move_left",
	&"move_right",
	&"look_left",
	&"look_right",
	&"look_up",
	&"look_down",
	&"car_left",
	&"car_right",
	&"camera_forward",
	&"camera_back",
	&"camera_left",
	&"camera_right",
	&"camera_orbit_left",
	&"camera_orbit_right",
	&"camera_orbit_up",
	&"camera_orbit_down",
]

## Default pad buttons per action (action -> Array of button indices), read once.
static var _defaults := {}


static func apply(controls: ControlsSettings) -> void:
	for action: StringName in STICK_ACTIONS:
		if InputMap.has_action(action):
			InputMap.action_set_deadzone(action, controls.pad_deadzone)
	apply_buttons(controls.pad_buttons)


## Rebinds every action from its default pad buttons to the physical buttons doing their job.
static func apply_buttons(map: Dictionary) -> void:
	PadBinds.use(map)
	if _defaults.is_empty():
		_read_defaults()
	for action: StringName in _defaults:
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventJoypadButton:
				InputMap.action_erase_event(action, event)
		for job: int in _defaults[action]:
			var buttons: Array[int] = [job]
			if job in PadBinds.SWAPPABLE:
				buttons = PadBinds.physicals_in(map, job)
			for button: int in buttons:
				var event := InputEventJoypadButton.new()
				event.device = -1
				event.button_index = button as JoyButton
				InputMap.action_add_event(action, event)


static func _read_defaults() -> void:
	for action: StringName in InputMap.get_actions():
		for event: InputEvent in InputMap.action_get_events(action):
			var button := event as InputEventJoypadButton
			if button != null:
				var list: Array = _defaults.get_or_add(action, [])
				list.append(int(button.button_index))
