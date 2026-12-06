class_name CinematicCamera
extends Camera3D
## Camera flight in the menu background: hovers at a low height over the streets
## along a closed path ([CinematicPath]) and looks ahead.

## Flight speed in m/s.
const SPEED: float = 7.0
## Flight height above the street in m.
const HEIGHT: float = 6.5
## Height of the look-at point in m.
const LOOK_HEIGHT: float = 4.0
## Look-at point this far ahead on the path in m.
const LOOK_AHEAD: float = 22.0
## Sideways sway: amplitude in m and frequency in rad/s.
const SWAY: float = 1.2
const SWAY_RATE: float = 0.35
## Ferne Clipping-Ebene.
const FAR_PLANE: float = 500.0
## Minimum distance to building walls in m and how quickly the avoidance follows (1/s).
const WALL_GAP: float = 2.5
const DODGE_RATE: float = 3.0

## Building footprints (world xz) the camera stays out of; null = none.
var avoid: FootprintGrid
## Die geflogene Bahn.
var path: CinematicPath
## Distance traveled so far in m.
var travelled: float = 0.0
var _time: float = 0.0
var _dodge := Vector2.ZERO


## Turns on the camera and takes the field of view from the graphics options.
func _ready() -> void:
	current = true
	far = FAR_PLANE
	fov = float(Settings.data.graphics.fov)


## Takes over the path from closed waypoints (xz) ([method LaneRouter.loop_points]).
func follow_points(points: Array[Vector2]) -> void:
	if points.size() < 3:
		return
	path = CinematicPath.from_points(points)
	_apply()


## Keeps flying.
func _process(delta: float) -> void:
	if path == null:
		return
	travelled += SPEED * delta
	_time += delta
	_apply(delta)


## Sets position and view from the path.
func _apply(delta: float = 1.0) -> void:
	var p: Vector2 = path.sample(travelled)
	var dir: Vector2 = path.direction(travelled)
	p += Vector2(-dir.y, dir.x) * sin(_time * SWAY_RATE) * SWAY
	if avoid != null:
		var need := avoid.push_out(p, WALL_GAP) - p
		_dodge = _dodge.lerp(need, minf(1.0, delta * DODGE_RATE))
		p += _dodge
	var here := Vector3(p.x, HEIGHT, p.y)
	var t: Vector2 = path.look_target(travelled, LOOK_AHEAD)
	position = here
	look_at(Vector3(t.x, LOOK_HEIGHT, t.y), Vector3.UP)
