class_name CarHead
extends RefCounted
## Looking around while driving: the mouse turns the view freely, inside the car Q and E
## also look left and right. Once the mouse rests for a moment (and Q/E are let go) the
## view swings smoothly back to the front. Outside the mouse and the right stick move the camera
## around the vehicle; it only swings back while driving, and not at all if the player says so.

## Head turn limits (rad): over the shoulder, a little up and down; behind the car further.
const YAW_INSIDE := 2.4
const YAW_OUTSIDE := PI
const PITCH_MAX := 0.55
## Behind the car the camera climbs until it looks down steeply.
const PITCH_DOWN_OUTSIDE := 1.2
## Q/E: how far (rad) and how fast (rad/s) the head turns.
const KEY_YAW := 1.4
const KEY_SPEED := 4.0
## The view starts swinging back after this long without mouse (s), at this rate (1/s).
const REST_S := 1.2
const REST_OUTSIDE_S := 2.5
## From this speed on (m/s) the vehicle is driving.
const MOVING := 2.0
const RETURN_RATE := 2.5

## Head turn (yaw, pitch in rad), the view [PlayerCarCamera] shows.
var look := Vector2.ZERO
var _idle: float = REST_S


## Mouse movement [param amount] (rad, positive y = down) with the player's settings.
func mouse(amount: Vector2, inside: bool) -> void:
	if amount == Vector2.ZERO:
		return
	var controls: ControlsSettings = Settings.data.controls
	_turn(amount * controls.look_sensitivity, controls.invert_y, inside)


## The right stick moves the camera around the vehicle; inside it turns the head by [method step].
func stick(delta: float, inside: bool) -> void:
	var tilt := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if inside or tilt == Vector2.ZERO:
		return
	var controls: ControlsSettings = Settings.data.controls
	var amount := tilt * AvatarController.STICK_SPEED * delta * controls.pad_look_sensitivity
	_turn(amount, controls.pad_invert_y, false)


func _turn(turn: Vector2, invert: bool, inside: bool) -> void:
	if inside:
		look.x = clampf(look.x - turn.x, -YAW_INSIDE, YAW_INSIDE)
	else:
		look.x = wrapf(look.x - turn.x, -YAW_OUTSIDE, YAW_OUTSIDE)
	var down := PITCH_MAX if inside else PITCH_DOWN_OUTSIDE
	look.y = clampf(look.y + (turn.y if invert else -turn.y), -down, PITCH_MAX)
	_idle = 0.0


## One frame: Q/E ([param keys], -1..1, positive = left) only [param inside]; without input
## the view eases back to the front. [param speed] (m/s) counts outside.
func step(delta: float, keys: float, inside: bool, speed := INF) -> void:
	_idle += delta
	if inside and keys != 0.0:
		look.x = move_toward(look.x, keys * KEY_YAW, KEY_SPEED * delta)
		look.y = move_toward(look.y, 0.0, KEY_SPEED * delta)
		_idle = REST_S
		return
	if _idle < (REST_S if inside else REST_OUTSIDE_S):
		return
	if not inside and (absf(speed) < MOVING or not Settings.data.controls.car_camera_return):
		return
	var k := 1.0 - exp(-RETURN_RATE * delta)
	look = look.lerp(Vector2.ZERO, k)
	if look.length() < 0.001:
		look = Vector2.ZERO


## Straight ahead at once (getting in, switching the view).
func reset() -> void:
	look = Vector2.ZERO
	_idle = REST_S
