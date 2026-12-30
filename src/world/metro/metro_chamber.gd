class_name MetroChamber
extends StaticBody3D
## A resting copy of a car's inside, far below the city. Who rides is moved in here with the
## same rules as in rooms and shown at the same place in the running car, so walls and doors
## hold at any speed. Beside the doors lies a piece of platform.

## Way through the bellows: half width, and where it begins and ends from the middle (m).
const PASSAGE := 0.62
const PASSAGE_FROM := 7.15
const PASSAGE_TO := 9.0
const PASSAGE_TOP := 2.86
## Benches are as high as the highest step one climbs; this on top keeps figures off them.
const BENCHES: Array[Vector2] = [Vector2(-6.81, 0.7), Vector2(-2.5, 2.0), Vector2(2.5, 2.0)]
const BENCH_LAST := Vector2(6.81, 0.7)
const BENCH_X := 0.89
const BENCH_Y := 1.55
const BENCH_SIZE := Vector2(0.46, 0.2)
## Only the camera reaches these: screens below the ceiling and the slopes beside it.
const SCREENS := Vector3(0.56, 2.93, 1.46)
const SCREEN_SIZE := Vector3(0.5, 0.31, 0.08)
const SLOPE := Vector3(0.89, 2.97, 0.0)
const SLOPE_SIZE := Vector3(0.1, 0.61, 14.4)
const SLOPE_TILT := 1.02
## Depth of the copies and distance between them (m).
const DEPTH := -700.0
const APART := 60.0
const DOORS: Array[float] = [-5.0, 0.0, 5.0]
## Doors: distance from the middle, size of the closed leaf (m).
const DOOR_X := 1.112
const DOOR_SIZE := Vector3(0.12, 2.1, 1.5)
const FLOOR := 0.95

var _left: Array[CollisionShape3D] = []
var _right: Array[CollisionShape3D] = []


## Copy of the car [param part] ([constant MetroStock.END] or [constant MetroStock.MIDDLE]).
static func create(part: String, slot: int) -> MetroChamber:
	var out := MetroChamber.new()
	out.name = "Wagenraum_%d" % slot
	out.position = Vector3(slot * APART, DEPTH, 0.0)
	var walls := CollisionShape3D.new()
	walls.shape = MetroKit.shape(MetroStock.mesh(MetroStock.KINDS[0], part, MetroStock.WALLS))
	out.add_child(walls)
	for side: float in [-1.0, 1.0]:
		out._box(Vector3(2.0, 0.3, 15.0), Vector3(side * 2.05, FLOOR - 0.15, 0.0))
		for z: float in DOORS:
			var at := Vector3(side * DOOR_X, FLOOR + DOOR_SIZE.y * 0.5, z)
			(out._left if side < 0.0 else out._right).append(out._box(DOOR_SIZE, at))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			out._box(SCREEN_SIZE, SCREENS * Vector3(x, 1.0, z))
		out._box(SLOPE_SIZE, SLOPE * Vector3(x, 1.0, 1.0)).rotation.z = x * SLOPE_TILT
	for b: Vector2 in BENCHES + ([] if part == MetroStock.END else [BENCH_LAST]):
		for side: float in [-1.0, 1.0]:
			var size := Vector3(BENCH_SIZE.x, BENCH_SIZE.y, b.y)
			out._box(size, Vector3(side * BENCH_X, BENCH_Y, b.x))
	for end: float in [1.0] if part == MetroStock.END else [1.0, -1.0]:
		var long := PASSAGE_TO - PASSAGE_FROM
		var z := end * (PASSAGE_FROM + long * 0.5)
		out._box(Vector3(2.0 * PASSAGE + 0.4, 0.3, long), Vector3(0.0, FLOOR - 0.15, z))
		var top := Vector3(0.0, PASSAGE_TOP + 0.1, z)
		out._box(Vector3(2.0 * PASSAGE + 0.4, 0.2, long), top)
		for side: float in [-1.0, 1.0]:
			var wall := Vector3(side * (PASSAGE + 0.1), FLOOR + 1.1, z)
			out._box(Vector3(0.2, 2.2, long), wall)
	return out


## Opens the doors on [param side] (-1 left, 1 right, 0 none) of the model.
func open(side: float) -> void:
	for c: CollisionShape3D in _left:
		c.disabled = side < 0.0
	for c: CollisionShape3D in _right:
		c.disabled = side > 0.0


func _box(size: Vector3, at: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	c.shape = shape
	c.position = at
	add_child(c)
	return c
