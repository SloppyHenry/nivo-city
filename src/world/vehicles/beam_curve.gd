class_name BeamCurve
extends RefCounted
## Bends the AI cars' headlights into curves.
##
## Per car it measures the signed curvature (turn of the heading per metre
## driven) and smooths it over time. In a curve the light cone turns toward
## the inside of the curve (it aims at the chord of the arc instead of
## straight ahead) and gets shorter, so it no longer shoots across the
## sidewalk into the houses.

## Below this distance moved per frame the curvature stays unchanged (m).
const MIN_STEP: float = 0.01
## Smoothing rate of the curvature per second.
const SMOOTH_RATE: float = 6.0
## Shortening per curvature (1/m): radius 8 m leaves about 40 % length.
const SHORTEN: float = 4.8
## Shortest cone and shortest headlight range as a share of the full length.
const MIN_SHARE: float = 0.35
## Share of the arc angle the cone turns: 0.5 = toward the chord.
const AIM_SHARE: float = 0.5

## Per car (instance id): [last heading, last position, smoothed curvature].
var _state: Dictionary = {}


## Takes the new pose of [param car] and returns the smoothed signed curvature.
func update(car: Object, heading: Vector2, pos: Vector2, delta: float) -> float:
	var id: int = car.get_instance_id()
	if not _state.has(id):
		_state[id] = [heading, pos, 0.0]
		return 0.0
	var s: Array = _state[id]
	var moved: float = pos.distance_to(s[1])
	var k: float = s[2]
	if moved > MIN_STEP:
		var raw: float = (s[0] as Vector2).angle_to(heading) / moved
		k = lerpf(k, raw, clampf(SMOOTH_RATE * delta, 0.0, 1.0))
		s[0] = heading
		s[1] = pos
		s[2] = k
	return k


## Last smoothed curvature of [param car]; 0 if unknown.
func current(car: Object) -> float:
	var s: Variant = _state.get(car.get_instance_id())
	return 0.0 if s == null else float(s[2])


## Share of the full length left at curvature [param k].
static func share(k: float) -> float:
	return clampf(1.0 - absf(k) * SHORTEN, MIN_SHARE, 1.0)


## Direction the cone of [param length] points at curvature [param k].
static func aim(heading: Vector2, k: float, length: float) -> Vector2:
	return heading.rotated(k * length * AIM_SHARE)


## Forgets cars that no longer exist.
func prune(alive: Array[Vehicle]) -> void:
	var keep: Dictionary = {}
	for car: Vehicle in alive:
		keep[car.get_instance_id()] = true
	for id: int in _state.keys():
		if not keep.has(id):
			_state.erase(id)
