class_name OrbitCamera
extends Camera3D
## Follow camera on foot: freely rotatable around the figure, pitch limited, distance via the
## mouse wheel. In front of buildings and above the ground it shortens the distance.

## Pitch limits down and up (rad).
const PITCH_MIN := -PI / 3.0
const PITCH_MAX := PI * 2.0 / 9.0
const PITCH_START := -0.22
const DIST_MIN := 2.0
const DIST_MAX := 8.0
const DIST_START := 4.5
const INDOOR_DIST_MAX := 2.5
const ZOOM_STEP := 0.5
## Look-at point above the figure's feet.
const PIVOT_HEIGHT := 1.4
## Distance to walls and minimum camera height.
const WALL_GAP := 0.25
const MIN_HEIGHT := 0.25
const MIN_CLIPPED := 0.3
## How quickly the distance grows again after an obstacle.
const GROW_RATE := 6.0

## Yaw around y; 0 = toward +z.
var yaw: float = 0.0
## Pitch; negative looks down.
var pitch: float = PITCH_START
## Desired distance (mouse wheel).
var distance: float = DIST_START
var _current: float = DIST_START
## Real building footprints; when set they are checked in addition to the lots.
var walls: FootprintGrid = null


## Turns by [param turn] (right positive) and raises the view by [param up].
func look(turn: float, up: float) -> void:
	yaw = wrapf(yaw - turn, -PI, PI)
	pitch = clampf(pitch + up, PITCH_MIN, PITCH_MAX)


func zoom(steps: float) -> void:
	distance = clampf(distance + steps * ZOOM_STEP, DIST_MIN, DIST_MAX)


## Places it behind the figure facing [param p_yaw].
func reset_behind(p_yaw: float) -> void:
	yaw = p_yaw
	pitch = PITCH_START
	_current = distance


## View direction (3D, length 1).
func view_direction() -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))


## Positions the camera around [param pivot]; [param delta] 0 sets it immediately.
## Optional [param clip] (`func(pivot: Vector3, at: Vector3) -> Vector3`) pulls in smoothly indoors.
func follow(pivot: Vector3, lots: Array[Rect2], delta: float, clip: Callable = Callable()) -> void:
	var back := -view_direction()
	var indoors := walls != null and walls.blocks(pivot)
	var wanted := minf(distance, INDOOR_DIST_MAX) if indoors else distance
	var free := wanted if indoors else free_distance(pivot, back, wanted, lots)
	if not indoors:
		free = minf(
			free, maxf(wanted * grid_share(walls, pivot, pivot + back * wanted), MIN_CLIPPED)
		)
	if clip.is_valid() and is_inside_tree():
		var clipped: Vector3 = clip.call(pivot, pivot + back * free)
		free = minf(free, maxf(pivot.distance_to(clipped), MIN_CLIPPED))
	if delta <= 0.0 or free < _current:
		_current = free
	else:
		_current = lerpf(_current, free, 1.0 - exp(-GROW_RATE * delta))
	var at := pivot + back * _current
	if is_inside_tree():
		global_position = at
		look_at(at - back, Vector3.UP)


## Free distance from [param pivot] in direction [param back], at most [param wanted].
static func free_distance(
	pivot: Vector3, back: Vector3, wanted: float, lots: Array[Rect2]
) -> float:
	var share := 1.0
	var end := pivot + back * wanted
	if end.y < MIN_HEIGHT:
		share = (pivot.y - MIN_HEIGHT) / (pivot.y - end.y)
	var from := Vector2(pivot.x, pivot.z)
	var to := Vector2(end.x, end.z)
	var span := Rect2(from, Vector2.ZERO).expand(to).grow(WALL_GAP)
	for lot: Rect2 in lots:
		if not span.intersects(lot):
			continue
		share = minf(share, entry_share(from, to, lot.grow(WALL_GAP)))
	return maxf(wanted * share, MIN_CLIPPED)


## Fraction of the path until it enters [param box]; 1 if it passes by or starts
## inside.
static func entry_share(from: Vector2, to: Vector2, box: Rect2) -> float:
	if box.has_point(from):
		return 1.0
	var way := to - from
	var near := 0.0
	var far := 1.0
	for axis: int in 2:
		if absf(way[axis]) < 1e-6:
			if from[axis] < box.position[axis] or from[axis] > box.end[axis]:
				return 1.0
			continue
		var a := (box.position[axis] - from[axis]) / way[axis]
		var b := (box.end[axis] - from[axis]) / way[axis]
		near = maxf(near, minf(a, b))
		far = minf(far, maxf(a, b))
	return near if near <= far else 1.0


## Fraction of the way from [param from] to [param to] that stays outside the buildings
## of [param grid] (with [constant WALL_GAP] before the wall); 1 if the way is free.
static func grid_share(grid: FootprintGrid, from: Vector3, to: Vector3) -> float:
	if grid == null or grid.blocks(from):
		return 1.0
	var length := from.distance_to(to)
	if length < 1e-4:
		return 1.0
	var steps := ceili(length / 0.2)
	for i: int in range(1, steps + 1):
		var t := float(i) / float(steps)
		if grid.blocks(from.lerp(to, t)):
			return maxf(t - WALL_GAP / length, 0.0)
	return 1.0
