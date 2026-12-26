class_name MetroChamber
extends StaticBody3D
## A resting copy of a car's inside, far below the city. Who rides is moved in here with the
## same rules as in rooms and shown at the same place in the running car, so walls and doors
## hold at any speed. Beside the doors lies a piece of platform.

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


static func create(file: String, slot: int) -> MetroChamber:
	var out := MetroChamber.new()
	out.name = "Wagenraum_%d" % slot
	out.position = Vector3(slot * APART, DEPTH, 0.0)
	var skip: Array[String] = [MetroKit.DOOR, MetroKit.FAR, MetroKit.GRIPS]
	var walls := CollisionShape3D.new()
	walls.shape = MetroKit.shape(MetroKit.mesh(file, Color.WHITE, "", skip))
	out.add_child(walls)
	for side: float in [-1.0, 1.0]:
		out._box(Vector3(2.0, 0.3, 15.0), Vector3(side * 2.05, FLOOR - 0.15, 0.0))
		for z: float in DOORS:
			var at := Vector3(side * DOOR_X, FLOOR + DOOR_SIZE.y * 0.5, z)
			(out._left if side < 0.0 else out._right).append(out._box(DOOR_SIZE, at))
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
