class_name TaxiSeat
extends RefCounted
## The player's seat in a taxi: looking around and the keys that get out.

## Head turn limits in the taxi (rad): almost over the shoulder, up and down a little.
const LOOK_YAW := 2.6
const LOOK_PITCH := 0.6


## Turns the head in [param car] by [param amount] (rad; positive y = mouse/stick down) with
## the mouse or, with [param pad], the stick settings.
static func look(car: PlayerCar, amount: Vector2, pad: bool) -> void:
	if amount == Vector2.ZERO:
		return
	var controls: ControlsSettings = Settings.data.controls
	var turn := amount * (controls.pad_look_sensitivity if pad else controls.look_sensitivity)
	var invert := controls.pad_invert_y if pad else controls.invert_y
	var head := car.look
	head.x = clampf(head.x - turn.x, -LOOK_YAW, LOOK_YAW)
	head.y = clampf(head.y + (turn.y if invert else -turn.y), -LOOK_PITCH, LOOK_PITCH)
	car.look = head


static func wants_out(event: InputEvent) -> bool:
	for action: StringName in [&"enter_car", &"toggle_drive", &"ui_cancel"]:
		if event.is_action_pressed(action):
			return true
	return false
