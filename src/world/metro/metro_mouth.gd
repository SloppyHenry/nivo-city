class_name MetroMouth
extends Node3D
## Entrance on the pavement: railing on three sides under a light roof, plates with station and
## line, and the floor right in front, on which figures step from the street onto the stairs.
## Its origin is the middle of the opening on the street, one walks in from -z.

const MODEL := "eingang_dach"
## Tall sign with the U on the roof, seen from afar; its place on the roof (m).
const MAST := "saeule_gross"
const MAST_AT := Vector3(0.0, 3.4, 2.9)
## The direction sign hangs under the back edge of the roof: width and upper edge (m).
const SIGN_WIDTH := 2.4
const SIGN_HEIGHT := 2.74
## Plates at the front edge of the roof: place along, lower edge above the street, size (m).
const FRONT := -4.56
const PLATE_HEIGHT := 3.1
const NAME_SIZE := Vector2(2.6, 0.39)
const LINE_SIZE := Vector2(0.6, 0.6)
const PLATE_GAP := 0.05
## Floor in front of the stairs (across, along) in m; it lies in the pavement.
const FLOOR := Vector2(4.0, 3.0)
const FLOOR_THICK := 0.3

## Closes the edge of the pavement; stays with the stairs, wherever the entrance moves.
var lining := MetroLining.new()
var _shaft := Transform3D.IDENTITY
## Own height before the first [method settle]; NAN until then.
var _level := NAN


## [param rows] tell where the trains of the platform below go, [param station] is its name,
## [param line] that of the line.
static func create(
	s: MetroLayout.Shaft, color: Color, rows: PackedStringArray, station := "", line := ""
) -> MetroMouth:
	var out := MetroMouth.new()
	out._shaft = s.xf
	out._build(color)
	var board := MetroSign.create(rows, SIGN_WIDTH)
	board.position = Vector3(0.0, SIGN_HEIGHT, MetroLayout.OPENING.y * 0.5)
	out.add_child(board)
	out._plates(station, line, color)
	out.add_child(out.lining)
	out.lining.fit(s.xf, func(_x: float, _z: float) -> float: return NAN)
	return out


## Puts the entrance on the ground beside [param road]: the station lies level, the pavement
## above may slope.
func settle(road: RoadHeight) -> void:
	var ground := road.terrain()
	var front := _shaft * Vector3(0.0, 0.0, -MetroLayout.OPENING.y * 0.5 - 1.0)
	if is_nan(_level):
		_level = position.y
	var up := ground.height_at(front.x, front.z) - _shaft.origin.y
	position.y = _level + up
	lining.position.y = -up
	var pavement := func(x: float, z: float) -> float:
		var y := road.height_at(x, z, _shaft.origin.y + up)
		return road.ground_at(x, z) if is_nan(y) else y
	lining.fit(_shaft, pavement, up + MetroLining.IN_WALL)


func _build(color: Color) -> void:
	var look := MeshInstance3D.new()
	look.mesh = MetroKit.outdoor(MODEL, color)
	add_child(look)
	var mast := MeshInstance3D.new()
	mast.mesh = MetroKit.outdoor(MAST, color)
	mast.position = MAST_AT
	add_child(mast)
	var line := GroundOpenings.railing(Transform3D.IDENTITY)
	var body := StaticBody3D.new()
	add_child(body)
	for i: int in line.size() - 1:
		var way := line[i + 1] - line[i]
		var turn := Basis(Vector3.UP, atan2(way.x, way.z))
		var middle := line[i] + way * 0.5
		var wall := Vector3(GroundOpenings.RAIL_HALF * 2.0, 3.0, way.length())
		_solid(body, wall, Transform3D(turn, middle + Vector3.UP * 0.9))
	var z := -(MetroLayout.OPENING.y + FLOOR.y) * 0.5
	var floor_at := Vector3(0.0, -FLOOR_THICK * 0.5, z)
	_solid(body, Vector3(FLOOR.x, FLOOR_THICK, FLOOR.y), Transform3D(Basis.IDENTITY, floor_at))


## Neon where there is a picture of the name, plain letters else.
func _plates(station: String, line: String, color: Color) -> void:
	var up := PLATE_HEIGHT
	if not station.is_empty():
		var plate := MetroPlate.of_station(station, NAME_SIZE.x)
		if plate == null:
			plate = MetroPlate.lettered(station.to_upper(), NAME_SIZE, NeonPalette.SNOW)
		up = _stack(plate, up)
	if not line.is_empty():
		var plate := MetroPlate.of_line(line, LINE_SIZE.x)
		if plate == null:
			plate = MetroPlate.lettered(line, LINE_SIZE, color)
		_stack(plate, up)


## Puts [param plate] with its lower edge at [param up]; returns where the next one begins.
func _stack(plate: MetroPlate, up: float) -> float:
	plate.position = Vector3(0.0, up + plate.height() * 0.5, FRONT)
	add_child(plate)
	return up + plate.height() + PLATE_GAP


func _solid(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var c := CollisionShape3D.new()
	c.shape = shape
	c.transform = xf
	body.add_child(c)
