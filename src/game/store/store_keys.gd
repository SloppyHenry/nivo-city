class_name StoreKeys
extends RefCounted
## The keys in a shop, for keyboard, mouse and pad: take (F, left click, X), put back (R,
## right click, B), extra (E, Y), next compartment (Tab), one step beside (D-pad; arrow keys
## and A / D where the figure stands still).

enum Act { NONE, TAKE, BACK, EXTRA, NEXT, STEP }

const PAD: Dictionary = {
	JOY_BUTTON_X: Act.TAKE,
	JOY_BUTTON_B: Act.BACK,
	JOY_BUTTON_Y: Act.EXTRA,
	JOY_BUTTON_DPAD_LEFT: Act.STEP,
	JOY_BUTTON_DPAD_RIGHT: Act.STEP,
	JOY_BUTTON_DPAD_UP: Act.STEP,
	JOY_BUTTON_DPAD_DOWN: Act.STEP,
}
const KEYS: Dictionary = {KEY_R: Act.BACK, KEY_E: Act.EXTRA, KEY_TAB: Act.NEXT}
const MOUSE: Dictionary = {MOUSE_BUTTON_LEFT: Act.TAKE, MOUSE_BUTTON_RIGHT: Act.BACK}
const STEPS: Dictionary = {
	JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT,
	JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT,
	JOY_BUTTON_DPAD_UP: Vector2i(0, 1),
	JOY_BUTTON_DPAD_DOWN: Vector2i(0, -1),
}


## Which [enum Act] the press [param event] is; NONE for anything else.
static func of(event: InputEvent) -> Act:
	if not event.is_pressed() or event.is_echo():
		return Act.NONE
	if event is InputEventJoypadButton:
		return PAD.get((event as InputEventJoypadButton).button_index, Act.NONE)
	if event is InputEventMouseButton:
		return MOUSE.get((event as InputEventMouseButton).button_index, Act.NONE)
	if event.is_action_pressed("interact"):
		return Act.TAKE
	if event is InputEventKey:
		return KEYS.get((event as InputEventKey).physical_keycode, Act.NONE)
	return Act.NONE


## Direction of a step (x right, y up); [param standing]: arrow keys and A / D count too.
static func step(event: InputEvent, standing := false) -> Vector2i:
	if not event.is_pressed():
		return Vector2i.ZERO
	if event is InputEventJoypadButton:
		return STEPS.get((event as InputEventJoypadButton).button_index, Vector2i.ZERO)
	if standing and event.is_action_pressed("move_left"):
		return Vector2i.LEFT
	if standing and event.is_action_pressed("move_right"):
		return Vector2i.RIGHT
	return Vector2i.ZERO
