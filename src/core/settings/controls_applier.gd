class_name ControlsApplier
extends RefCounted
## Applies the controls section: the stick dead zone of all stick actions.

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


static func apply(controls: ControlsSettings) -> void:
	for action: StringName in STICK_ACTIONS:
		if InputMap.has_action(action):
			InputMap.action_set_deadzone(action, controls.pad_deadzone)
