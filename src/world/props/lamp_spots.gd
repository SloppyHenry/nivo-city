class_name LampSpots
extends Node
## Lays the light spots of the street lamps on the drawn sidewalk. A pole stands at the height of
## the center line, and the sidewalk beside it runs up to some decimeters higher or lower: a spot
## laid by the pole is cut off or hidden there.

## Samples along the street (m) and from the pole towards the roadway (m).
const ALONG: Array[float] = [-5.0, -2.5, 0.0, 2.5, 5.0]
const ACROSS: Array[float] = [0.0, 1.5, 4.0]
## The spot lies this far above the sidewalk (m).
const CLEAR := 0.06
## A surface further away from the pole than this belongs to something else (m).
const NEAR := 1.2
## Where the sidewalk is out of reach of the foot, it is looked for at the terrain up to this far
## from it (m); further away a bridge or a tunnel lies in between.
const FAR := 3.0

## Time per frame (µs), and the streets count as finished after this time without a change (s).
const FRAME_US := 1000
const REST := 0.5

var _layout: LampLayout = null
var _road: RoadHeight = null
## Called with the place of every spot (Array[Transform3D]).
var _show: Callable
## Streets the spots were laid on and those seen last, and how long they have been there (s).
var _laid := Vector2i(-1, -1)
var _seen := Vector2i(-1, -1)
var _rest := 0.0
var _places: Array[Transform3D] = []


## Lays the spots of [param layout] on [param road] and again whenever the streets change.
static func attach(parent: Node, layout: LampLayout, road: RoadHeight, show: Callable) -> void:
	var out := LampSpots.new()
	out.name = "LampSpots"
	out._layout = layout
	out._road = road
	out._show = show
	parent.add_child(out)


func _process(delta: float) -> void:
	var store := _road.store()
	if store != null and not store.is_ready():
		return
	var now := Vector2i(_road.stamp(), 0 if store == null else 1)
	if now != _seen:
		_seen = now
		_rest = 0.0
		_places.clear()
	_rest += delta
	if _seen == _laid or _rest < REST:
		return
	var end := Time.get_ticks_usec() + FRAME_US
	while _places.size() < _layout.count() and Time.get_ticks_usec() < end:
		var i := _places.size()
		_places.append(place(_road, _layout.positions[i], _layout.facings[i]))
	if _places.size() == _layout.count():
		_laid = _seen
		_show.call(_places.duplicate())
		_places.clear()


## Place of the spot of a lamp at [param foot]: it leans with the sidewalk and lies closely above
## it; level where there is none.
static func place(road: RoadHeight, foot: Vector3, facing: Vector3) -> Transform3D:
	var lie: Variant = _lie(road, foot, facing)
	if lie == null:
		return level(foot)
	var v := lie as Vector3
	var lean := Basis(Vector3(1.0, v.x, 0.0), Vector3.UP, Vector3(0.0, v.z, 1.0))
	return Transform3D(lean, foot + Vector3.UP * v.y)


## Level spot at the usual height of a sidewalk above the pole at [param foot].
static func level(foot: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, foot + Vector3.UP * StreetLamps.GROUND_Y)


## Rise in x and z, height above [param foot] in y; null without a sidewalk.
static func _lie(road: RoadHeight, foot: Vector3, facing: Vector3) -> Variant:
	var along := Vector3(-facing.z, 0.0, facing.x)
	var base := foot.y
	if is_nan(road.height_at(foot.x, foot.z, base)):
		var beside := road.ground_at(foot.x, foot.z)
		if absf(beside - base) < FAR:
			base = beside
	var walk: Array[Vector2] = []
	var all: Array[Vector2] = []
	for across: float in ACROSS:
		for way: float in ALONG:
			var q := foot + along * way + facing * across
			var y := road.height_at(q.x, q.z, base) - base
			if is_nan(y) or absf(y) > NEAR:
				continue
			all.append(Vector2(way, y))
			if across == ACROSS[0]:
				walk.append(all[-1])
	if walk.is_empty():
		return null
	var grade := _grade(walk)
	var lift := -INF
	for p: Vector2 in all:
		lift = maxf(lift, p.y - grade * p.x)
	return Vector3(along.x * grade, base - foot.y + lift + CLEAR, along.z * grade)


## Slope of the straight line that fits [param points] best.
static func _grade(points: Array[Vector2]) -> float:
	var middle := Vector2.ZERO
	for p: Vector2 in points:
		middle += p / points.size()
	var sum := Vector2.ZERO
	for p: Vector2 in points:
		sum += Vector2((p.x - middle.x) ** 2, (p.x - middle.x) * (p.y - middle.y))
	return sum.y / sum.x if sum.x > 0.01 else 0.0
