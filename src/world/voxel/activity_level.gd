class_name ActivityLevel
extends RefCounted
## Activity levels by distance to the camera: near figures update every
## frame, medium ones only every 4th frame with four times the frame time, far ones
## don't update at all and are invisible.

## Full level: every frame time, visible.
const FULL: int = 0
## Coarse level: only every 4th frame with four times the frame time.
const COARSE: int = 1
## Sleeping level: no update, invisible.
const SLEEP: int = 2
## Below this distance the level is full.
const NEAR_M: float = 160.0
## Below this distance the level is coarse, beyond it sleeps.
const MID_M: float = 360.0
## Coarse levels only update every 4th frame.
const COARSE_EVERY: int = 4


## The level for [dist] meters distance to the camera.
static func level(dist: float) -> int:
	if dist < NEAR_M:
		return FULL
	if dist < MID_M:
		return COARSE
	return SLEEP


## Darf [p_level] in Frame [frame] arbeiten? Schlafende arbeiten nie.
static func updates(p_level: int, frame: int) -> bool:
	if p_level == SLEEP:
		return false
	return p_level == FULL or frame % COARSE_EVERY == 0


## The frame time for [p_level]: coarse levels work with four times as much.
static func scaled_delta(p_level: int, delta: float) -> float:
	if p_level == COARSE:
		return delta * COARSE_EVERY
	return delta


## Distance from [param at] to the nearest center: [param origin] or one from [param extra].
static func nearest(at: Vector3, origin: Vector3, extra: Array[Vector3]) -> float:
	var best := origin.distance_to(at)
	for o: Vector3 in extra:
		best = minf(best, Vector2(o.x - at.x, o.z - at.z).length())
	return best
