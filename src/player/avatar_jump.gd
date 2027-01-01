class_name AvatarJump
extends RefCounted
## A jump on foot (Space / pad A): only from the ground, a short arc and a landing. The height
## is an offset above the ground the figure walks on, so walls, floors and the camera keep
## working as before; only the visible body rises.

## Take-off speed (m/s): about 0.55 m high, under every interior ceiling.
const SPEED := 3.3
## Gravity (m/s²).
const GRAVITY := 9.81
## Pause after landing before the next jump (s).
const COOLDOWN := 0.15

## Height above the ground (m), 0 on the ground.
var height := 0.0
## Jumps so far; the server tells the other players when it changes ([JumpRules]).
var count := 0
var _velocity := 0.0
var _rest := 0.0


## On the ground (and rested) a jump may start.
func grounded() -> bool:
	return height <= 0.0 and _velocity <= 0.0


## Starts a jump if [param allowed] and on the ground; true if it started.
func start(allowed: bool) -> bool:
	if not allowed or not grounded() or _rest > 0.0:
		return false
	_velocity = SPEED
	height = 0.0001
	count = (count + 1) % JumpRules.ROUND
	return true


## Upward speed now (m/s).
func velocity() -> float:
	return _velocity


## Ends the jump in the air: something else moves the figure now ([FigureFall]).
func stop() -> void:
	height = 0.0
	_velocity = 0.0


## Advances by [param delta]; returns true in the step the figure lands.
func step(delta: float) -> bool:
	_rest = maxf(0.0, _rest - delta)
	if grounded():
		return false
	_velocity -= GRAVITY * delta
	height += _velocity * delta
	if height > 0.0:
		return false
	height = 0.0
	_velocity = 0.0
	_rest = COOLDOWN
	return true
