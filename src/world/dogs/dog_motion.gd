class_name DogMotion
extends RefCounted
## Pure movement rules of a little dog on the leash.
##
## All positions are in the xz plane as [Vector2] (x, y = z direction).

## Maximum leash length in meters.
const LEASH_MAX: float = 1.6

## Target offset of the dog: ahead of and beside the owner.
const AHEAD: float = 0.5
const SIDE: float = 0.55

## Factor for the allowed dog speed relative to the owner.
const SPEED_FACTOR: float = 1.4

## Minimum owner speed; below it the dog still follows.
const MIN_SPEED: float = 0.0
const IDLE_PACE: float = 0.5

## Leg swing and step frequency.
const LEG_SWING: float = 0.8
const STRIDE_PER_METER: float = 5.0


## Dog target: ahead of and to the right of the owner.
static func goal(owner_pos: Vector2, heading: Vector2) -> Vector2:
	var beside: Vector2 = Vector2(heading.y, -heading.x) * SIDE
	return owner_pos + heading * AHEAD + beside


## Dog step: limited speed, then leash length.
static func step(
	dog: Vector2, goal_pos: Vector2, owner_pos: Vector2, owner_speed: float, delta: float
) -> Vector2:
	var pace: float = maxf(owner_speed, IDLE_PACE) * SPEED_FACTOR * delta
	var pos: Vector2 = dog.move_toward(goal_pos, pace)
	if pos.distance_to(owner_pos) > LEASH_MAX:
		pos = owner_pos + (pos - owner_pos).normalized() * LEASH_MAX
	return pos


## Leg angle depending on the walk phase; rear opposite to front.
static func leg_angle(phase: float, front: bool) -> float:
	var angle: float = sin(phase) * LEG_SWING
	if not front:
		return -angle
	return angle
