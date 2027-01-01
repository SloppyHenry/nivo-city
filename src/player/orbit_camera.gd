class_name OrbitCamera
extends Camera3D
## Camera on foot: third person freely rotatable around the figure, pitch limited, distance via
## the mouse wheel; in front of buildings and above the ground it shortens the distance.
## In first person ([member first_person]) it sits at eye height and looks the same way.

## Pitch limits down and up (rad).
const PITCH_MIN := -PI / 3.0
const PITCH_MAX := PI * 2.0 / 9.0
const PITCH_START := -0.22
## Pitch limits in first person (rad).
const FP_PITCH_MIN := -1.35
const FP_PITCH_MAX := 1.35
## Eye above the feet and slightly ahead of the head's centre, in m.
const EYE_HEIGHT := 1.62
const EYE_AHEAD := 0.12
const DIST_MIN := 2.0
const DIST_MAX := 8.0
const DIST_START := 4.5
## Rooms are built larger than life (`interior/masse.rs`), so this fits between the walls.
const INDOOR_DIST_MAX := 3.2
const ZOOM_STEP := 0.5
## Look-at point above the figure's feet.
const PIVOT_HEIGHT := 1.4
## Distance to walls and minimum camera height.
const WALL_GAP := 0.25
const MIN_HEIGHT := 0.25
const MIN_CLIPPED := 0.3
## How quickly the distance grows again after an obstacle.
const GROW_RATE := 6.0
## Over the shoulder: sideways offset (m) and longest distance while [member shoulder] is on.
const SHOULDER_SIDE := 0.62
const SHOULDER_DIST := 2.1
const RIDING_UP := 0.2
## Between the seats of a car there is less room beside the figure (m).
const RIDING_SIDE := 0.38
## Closer behind than this (m), against a wall, it rises up to [constant RISE] and looks down
## past the figure, which would fill the picture or vanish otherwise.
const CRAMPED := 1.6
const RISE := 1.2
const LOOK_AHEAD := 0.8
## Closer to the figure than this (m) it would fill the picture and is not drawn.
const CROWDED := 0.65
const CROWDED_RIDING := 1.0
## How quickly [method turn_to] gets there, when it has arrived and what stops it (rad).
const TURN_RATE := 3.5
const TURNED := 0.003
const OWN_LOOK := 0.002

## Yaw around y; 0 = toward +z.
var yaw: float = 0.0
## Pitch; negative looks down.
var pitch: float = PITCH_START
## Desired distance (mouse wheel).
var distance: float = DIST_START
var _current: float = DIST_START
## How far it has risen for lack of room (0..1); eased, so narrow rooms do not make it hop.
var _lift := 0.0
## Real building footprints; when set they are checked in addition to the lots.
var walls: FootprintGrid = null
## First person: eyes of the figure instead of the camera behind it.
var first_person: bool = false
## Look past the figure's right shoulder, so it does not cover what one looks at (shops).
var shoulder: bool = false
## In a car of the subway: past the shoulder as well, a little higher ([MetroWorld]).
var riding: bool = false
## In a car: the camera glides along below this height instead of being stopped by the ceiling.
var head_y := INF
## Look-at point beside the figure (on a seat: towards the aisle).
var aside := Vector3.ZERO
var _side: float = 0.0
## Below the ground: only the rooms' own walls count ([method follow], `clip`).
var enclosed := false
## The camera stays [constant MIN_HEIGHT] above this (the water surface while swimming) and
## never rises above [member ceiling_y] (below the surface while diving).
var floor_y := 0.0
var ceiling_y := INF
## Terrain/road height `func(x: float, z: float, near: float) -> float` outdoors on land.
var ground: Callable = Callable()
## Where [method turn_to] turns the view: (yaw, pitch); INF = nowhere.
var _goal := Vector2.INF


## Turns by [param turn] (right positive) and raises the view by [param up].
func look(turn: float, up: float) -> void:
	if absf(turn) + absf(up) > OWN_LOOK:
		_goal = Vector2.INF
	yaw = wrapf(yaw - turn, -PI, PI)
	pitch = clamp_pitch(pitch + up)


## Turns the view smoothly to [param to] as seen from [param from], until the player looks around.
func turn_to(from: Vector3, to: Vector3) -> void:
	var way := to - from
	_goal = Vector2(atan2(way.x, way.z), clamp_pitch(atan2(way.y, Vector2(way.x, way.z).length())))


func _turn(delta: float) -> void:
	if not _goal.is_finite():
		return
	var share := 1.0 - exp(-TURN_RATE * delta)
	yaw = wrapf(lerp_angle(yaw, _goal.x, share), -PI, PI)
	pitch = lerpf(pitch, _goal.y, share)
	if absf(angle_difference(yaw, _goal.x)) + absf(pitch - _goal.y) < TURNED:
		_goal = Vector2.INF


## [param p] within the limits of the current perspective.
func clamp_pitch(p: float) -> float:
	if first_person:
		return clampf(p, FP_PITCH_MIN, FP_PITCH_MAX)
	return clampf(p, PITCH_MIN, PITCH_MAX)


## Switches between first and third person; the look direction stays.
func set_first_person(on: bool) -> void:
	first_person = on
	pitch = clamp_pitch(pitch)
	_current = MIN_CLIPPED if on else distance


## Whether the figure around [param pivot] would hide the view.
func hides_figure(pivot: Vector3) -> bool:
	var least := CROWDED_RIDING if riding else CROWDED
	return first_person or position.distance_to(pivot) < least


func zoom(steps: float) -> void:
	distance = clampf(distance + steps * ZOOM_STEP, DIST_MIN, DIST_MAX)


## Places it behind the figure facing [param p_yaw].
func reset_behind(p_yaw: float) -> void:
	_goal = Vector2.INF
	yaw = p_yaw
	pitch = 0.0 if first_person else PITCH_START
	_current = distance


## View direction (3D, length 1).
func view_direction() -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))


## Positions the camera around [param pivot]; [param delta] 0 sets it immediately.
## Optional [param clip] (`func(pivot: Vector3, at: Vector3) -> Vector3`) pulls in smoothly indoors.
func follow(pivot: Vector3, lots: Array[Rect2], delta: float, clip: Callable = Callable()) -> void:
	_turn(delta)
	if first_person:
		_follow_eyes(pivot)
		return
	if riding:
		pivot.y += RIDING_UP
		pivot += aside
	pivot += _shoulder_offset(pivot, delta, clip)
	var back := -view_direction()
	# Apartments lie below the map: the houses above them are no walls there.
	var below := enclosed or pivot.y < InteriorStreamer.INSTANCE_Y * 0.5
	var indoors := below or (walls != null and walls.blocks(pivot))
	var wanted := minf(distance, INDOOR_DIST_MAX) if indoors else distance
	if shoulder or riding:
		wanted = minf(wanted, SHOULDER_DIST)
	var free := wanted if indoors else free_distance(pivot, back, wanted, lots, floor_y)
	if not indoors:
		free = minf(
			free, maxf(wanted * grid_share(walls, pivot, pivot + back * wanted), MIN_CLIPPED)
		)
		if ground.is_valid():
			free = minf(
				free, maxf(free * ground_share(ground, pivot, pivot + back * free), MIN_CLIPPED)
			)
	if clip.is_valid():
		var clipped: Vector3 = clip.call(pivot, pivot + back * free)
		free = minf(free, maxf(pivot.distance_to(clipped), MIN_CLIPPED))
	if delta <= 0.0 or free < _current:
		_current = free
	else:
		_current = lerpf(_current, free, 1.0 - exp(-GROW_RATE * delta))
	var at := pivot + back * _current
	if not indoors and ground.is_valid():
		at.y = maxf(at.y, float(ground.call(at.x, at.z, at.y)) + MIN_HEIGHT)
	var cramped := clampf(1.0 - _current / CRAMPED, 0.0, 1.0)
	_lift = cramped if delta <= 0.0 else lerpf(_lift, cramped, 1.0 - exp(-GROW_RATE * delta))
	if _lift > 0.001:
		var up := at + Vector3.UP * RISE * _lift
		at = clip.call(at, up) if clip.is_valid() else up
	at.y = minf(at.y, minf(ceiling_y, head_y))
	# Top level, so local is global; this works outside the tree as well (tests).
	var aim := (at - back).lerp(pivot + view_direction() * LOOK_AHEAD, _lift)
	transform = Transform3D(Basis.looking_at(aim - at), at)


## Step to the right of [param pivot] for [member shoulder], as far as walls allow.
func _shoulder_offset(pivot: Vector3, delta: float, clip: Callable) -> Vector3:
	# In a tight spot the camera is close to the figure: straight behind, not inside an arm.
	var side := RIDING_SIDE if riding else SHOULDER_SIDE
	var goal := side * clampf(_current / SHOULDER_DIST, 0.0, 1.0)
	goal = goal if shoulder or riding else 0.0
	_side = goal if delta <= 0.0 else lerpf(_side, goal, 1.0 - exp(-GROW_RATE * delta))
	if _side < 0.01:
		return Vector3.ZERO
	var right := Vector3(-cos(yaw), 0.0, sin(yaw))
	if clip.is_valid():
		var end: Vector3 = clip.call(pivot, pivot + right * (_side + WALL_GAP))
		return right * clampf(pivot.distance_to(end) - WALL_GAP, 0.0, _side)
	return right * _side


## First person: at the eyes above [param pivot], looking along [method view_direction].
func _follow_eyes(pivot: Vector3) -> void:
	if not is_inside_tree():
		return
	var ahead := Vector3(sin(yaw), 0.0, cos(yaw)) * EYE_AHEAD
	var at := pivot + Vector3(0.0, EYE_HEIGHT - PIVOT_HEIGHT, 0.0) + ahead
	global_position = at
	look_at(at + view_direction(), Vector3.UP)


## Free distance from [param pivot] in direction [param back], at most [param wanted].
static func free_distance(
	pivot: Vector3, back: Vector3, wanted: float, lots: Array[Rect2], floor_at := 0.0
) -> float:
	var share := 1.0
	var end := pivot + back * wanted
	if end.y < floor_at + MIN_HEIGHT and pivot.y > end.y:
		share = maxf(pivot.y - floor_at - MIN_HEIGHT, 0.0) / (pivot.y - end.y)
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
## of [param grid] and the walls and floors of the car parks (with [constant WALL_GAP] before
## them); 1 if the way is free.
static func grid_share(grid: FootprintGrid, from: Vector3, to: Vector3) -> float:
	var length := from.distance_to(to)
	if length < 1e-4:
		return 1.0
	var parking := ParkingDecks.free_share(from, to)
	if parking < 1.0:
		return maxf(parking - WALL_GAP / length, 0.0)
	if grid == null or grid.blocks(from):
		return 1.0
	var steps := ceili(length / 0.2)
	for i: int in range(1, steps + 1):
		var t := float(i) / float(steps)
		if grid.blocks(from.lerp(to, t)):
			return maxf(t - WALL_GAP / length, 0.0)
	return 1.0


## Fraction of the path from [param from] to [param to] that stays [constant MIN_HEIGHT]
## above [param g] (`func(x, z, near) -> float`); 1 if clear.
static func ground_share(g: Callable, from: Vector3, to: Vector3) -> float:
	if not g.is_valid():
		return 1.0
	var length := from.distance_to(to)
	if length < 1e-4:
		return 1.0
	var steps := maxi(ceili(length / 0.2), 1)
	var prev_clear := from.y - (float(g.call(from.x, from.z, from.y)) + MIN_HEIGHT)
	for i: int in range(1, steps + 1):
		var p := from.lerp(to, float(i) / float(steps))
		var clear := p.y - (float(g.call(p.x, p.z, p.y)) + MIN_HEIGHT)
		if clear < 0.0:
			var frac := clampf(prev_clear / maxf(prev_clear - clear, 1e-6), 0.0, 1.0)
			return (float(i - 1) + frac) / float(steps)
		prev_clear = clear
	return 1.0
