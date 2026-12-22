class_name CarHead
extends RefCounted
## Looking around while driving: the mouse turns the view freely, inside the car Q and E
## also look left and right. Once the mouse rests for a moment (and Q/E are let go) the
## view swings smoothly back to the front. Outside only the mouse turns the camera.

## Head turn limits (rad): over the shoulder, a little up and down; behind the car further.
const YAW_INSIDE := 2.4
const YAW_OUTSIDE := PI
const PITCH_MAX := 0.55
## Q/E: how far (rad) and how fast (rad/s) the head turns.
const KEY_YAW := 1.4
const KEY_SPEED := 4.0
## The view starts swinging back after this long without mouse (s), at this rate (1/s).
const REST_S := 1.2
const RETURN_RATE := 2.5

## Head turn (yaw, pitch in rad), the view [PlayerCarCamera] shows.
var look := Vector2.ZERO
var _idle: float = REST_S


## Mouse movement [param amount] (rad, positive y = down) with the player's settings.
func mouse(amount: Vector2, inside: bool) -> void:
	if amount == Vector2.ZERO:
		return
	var controls: ControlsSettings = Settings.data.controls
	var turn := amount * controls.look_sensitivity
	var limit := YAW_INSIDE if inside else YAW_OUTSIDE
	look.x = clampf(look.x - turn.x, -limit, limit)
	look.y = clampf(look.y + (turn.y if controls.invert_y else -turn.y), -PITCH_MAX, PITCH_MAX)
	_idle = 0.0


## One frame: Q/E ([param keys], -1..1, positive = left) only [param inside]; without input
## the view eases back to the front.
func step(delta: float, keys: float, inside: bool) -> void:
	_idle += delta
	if inside and keys != 0.0:
		look.x = move_toward(look.x, keys * KEY_YAW, KEY_SPEED * delta)
		look.y = move_toward(look.y, 0.0, KEY_SPEED * delta)
		_idle = REST_S
		return
	if _idle < REST_S:
		return
	var k := 1.0 - exp(-RETURN_RATE * delta)
	look = look.lerp(Vector2.ZERO, k)
	if look.length() < 0.001:
		look = Vector2.ZERO


## Straight ahead at once (getting in, switching the view).
func reset() -> void:
	look = Vector2.ZERO
	_idle = REST_S
