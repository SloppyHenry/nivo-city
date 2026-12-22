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
const WALL_GAP: float = 5.0
const DODGE_RATE: float = 1.2
## Look-ahead for the avoidance: number of samples and their spacing along the path (m),
## so the camera drifts away from a facade early instead of bouncing off it.
const DODGE_SAMPLES: int = 6
const DODGE_STEP: float = 4.0
## Shift from the right lane toward the street center in m (away from the facades).
const CENTER_SHIFT: float = 2.0
## Search for the start spot: step along the track, room steps and the room that suffices (m).
const START_SCAN_STEP: float = 4.0
const START_ROOM_STEP: float = 1.0
const START_ROOM_MAX: float = 14.0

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
	Settings.changed.connect(
		func(_section: StringName) -> void: fov = float(Settings.data.graphics.fov)
	)


## Takes over the path from closed waypoints (xz) ([method LaneRouter.loop_points]).
func follow_points(points: Array[Vector2]) -> void:
	if points.size() < 3:
		return
	path = CinematicPath.from_points(points)
	travelled = open_start(path, avoid)
	_apply()


## Start distance on [param track] with the most room to the buildings on both sides,
## so the ride does not begin pressed against a facade; 0 without buildings.
static func open_start(track: CinematicPath, grid: FootprintGrid) -> float:
	if grid == null:
		return 0.0
	var best := 0.0
	var best_room := -1.0
	var d := 0.0
	while d < track.total:
		var p := track.sample(d)
		var room := 0.0
		while room < START_ROOM_MAX and grid.push_out(p, room + START_ROOM_STEP) == p:
			room += START_ROOM_STEP
		if room > best_room:
			best_room = room
			best = d
		d += START_SCAN_STEP
	return best


## Keeps flying.
func _process(delta: float) -> void:
	if path == null:
		return
	travelled += SPEED * delta
	_time += delta
	_apply(delta)


## Sets position and view from the path.
func _apply(delta: float = 1.0) -> void:
	var p := _point_at(travelled, _time)
	if avoid != null:
		_dodge = _dodge.lerp(_dodge_target(), minf(1.0, delta * DODGE_RATE))
		p += _dodge
	var here := Vector3(p.x, HEIGHT, p.y)
	var t: Vector2 = path.look_target(travelled, LOOK_AHEAD)
	position = here
	look_at(Vector3(t.x, LOOK_HEIGHT, t.y), Vector3.UP)


## Point on the path at distance [param d] including sway and center shift.
func _point_at(d: float, time: float) -> Vector2:
	var dir: Vector2 = path.direction(d)
	var right := Vector2(-dir.y, dir.x)
	return path.sample(d) + right * (sin(time * SWAY_RATE) * SWAY - CENTER_SHIFT)


## Avoidance offset the camera steers toward: the weighted mean of the offsets needed
## along the path ahead, but at least what the current spot needs.
func _dodge_target() -> Vector2:
	var sum := Vector2.ZERO
	var weights := 0.0
	var now := Vector2.ZERO
	for i: int in DODGE_SAMPLES:
		var d := travelled + i * DODGE_STEP
		var q := _point_at(d, _time + i * DODGE_STEP / SPEED)
		var need := avoid.push_out(q, WALL_GAP) - q
		if i == 0:
			now = need
		var w := 1.0 - float(i) / float(DODGE_SAMPLES)
		sum += need * w
		weights += w
	var ahead := sum / weights
	return now if now.length() > ahead.length() else ahead
