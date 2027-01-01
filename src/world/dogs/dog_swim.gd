class_name DogSwim
extends RefCounted
## The dog of somebody who fell into the water: it is pulled along on the leash, splashes in,
## paddles beside its owner and comes out with them (heights: [code]SwimNative.pet_step[/code],
## Rust; places: the crowd sim).

const SIZE := 0.5
## Height (m) of a dog of size 1, as [constant PetWater.HEIGHT].
const TALL := PetWater.HEIGHT
## How quickly it gets up the bank (m/s), and paddling (rad/s, rad).
const UP := 2.5
const PADDLE := 11.0
const PADDLE_SWING := 0.7

## In the water, or on its way out.
var active := false
var _y := 0.0
var _vy := 0.0
var _last := Vector3.ZERO


## Height of [param dog] at [param at] with land at [param land]; [param wet]: its owner is in
## the water.
func height(dog: Dog, at: Vector2, land: float, wet: bool, delta: float) -> float:
	if not wet and not active:
		return land
	if not active:
		active = true
		_y = dog.position.y
		_vy = 0.0
		dog.set_meta(WaveSources.SIZE_META, SIZE)
	var w := WaterQuery.at(at)
	var tall := TALL * dog.profile.dog_size
	if w.wet():
		var r: Vector2 = ClassDB.class_call_static(
			AvatarSwim.NATIVE, &"pet_step", _y, _vy, w.level, w.bed, tall, delta
		)
		_y = r.x
		_vy = r.y
	else:
		# Its owner still swims: it waits at the edge, where it stood.
		var to := maxf(land, w.bed) if wet else land
		_y = move_toward(_y, to, UP * delta)
		_vy = 0.0
		active = wet or absf(_y - land) > 0.01
	var here := Vector3(at.x, _y, at.y)
	var vel := (here - _last) / delta if delta > 0.0 and _last != Vector3.ZERO else Vector3.ZERO
	_last = here if active else Vector3.ZERO
	WaterQuery.bodies.report(dog, here, vel, w.immersion(_y), w.level, _y + tall < w.level)
	return _y


## Paddles with all four legs while it floats.
func paddle(dog: Dog) -> bool:
	if not active or not WaterQuery.at(dog.pos).wet():
		return false
	var swing := sin(dog.clock * PADDLE) * PADDLE_SWING
	dog.front_legs.rotation.x = swing - 0.5
	dog.back_legs.rotation.x = -swing + 0.3
	return true
