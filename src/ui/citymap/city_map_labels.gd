class_name CityMapLabels
extends RefCounted
## Writes the names onto a north-up city map: districts and landmarks on the whole city, squares
## and streets close up. A name that would cover another one stays away.

## Pixels per metre (1280 px screen): districts up to here, streets and squares from here on.
const DISTRICTS_TO := 1.3
const LANDMARKS_FROM := 0.22
const STREETS_FROM := 0.85
const SQUARES_FROM := 0.7
## A street name repeats only after this many pixels.
const REPEAT := 170.0
const STATION := NeonPalette.NEON_CYAN
## Where a name may stand, in half widths and lines from its place.
const SHIFTS: Array[Vector2] = [
	Vector2(0, 0),
	Vector2(0, -1),
	Vector2(0, 1),
	Vector2(0.6, 0),
	Vector2(-0.6, 0),
	Vector2(0, -2),
	Vector2(0, 2)
]

## Pixels already written on.
var taken: Array[Rect2] = []
## Pixels of the pins; districts may cover them if nothing else is free.
var pins: Array[Rect2] = []
var _item: CanvasItem
var _to_px: Transform2D
var _area: Rect2
var _spots: Dictionary[String, PackedVector2Array] = {}


## Draws the names of [param data] onto [param item]; [param blocked] are panels above the map.
func draw(
	item: CanvasItem,
	data: CityMapData,
	to_px: Transform2D,
	area: Rect2,
	blocked: Array[Rect2],
	marks: Array[Rect2] = []
) -> void:
	_item = item
	_to_px = to_px
	_area = area
	taken = blocked.duplicate()
	pins = marks
	_spots.clear()
	var ppm := to_px.get_scale().x * 2.0
	if ppm < DISTRICTS_TO:
		_names(data, CityMapNames.Rank.DISTRICT, 6, MapPalette.TEXT)
	if ppm >= LANDMARKS_FROM:
		_names(data, CityMapNames.Rank.LANDMARK, 6, MapPalette.TEXT)
	if ppm >= SQUARES_FROM:
		_names(data, CityMapNames.Rank.SQUARE, 7, MapPalette.SQUARE_NAME)
	_names(data, CityMapNames.Rank.WATER, 7, MapPalette.WATER_NAME)
	if ppm >= MapPins.BADGE_FROM:
		_stations(data)
	if ppm >= STREETS_FROM:
		_streets(data)


func _names(data: CityMapData, rank: CityMapNames.Rank, px: int, color: Color) -> void:
	for l: Dictionary in data.labels:
		if l["rank"] != rank:
			continue
		var words: String = l["name"]
		if rank == CityMapNames.Rank.DISTRICT:
			words = words.to_upper()
		var at: Vector2 = _to_px * (l["at"] as Vector2)
		if rank == CityMapNames.Rank.LANDMARK:
			_landmark(words, at, l["icon"], px)
			continue
		var wide := MapMarks.width(words, px)
		var box := _place(at, Vector2(wide + 4.0, px), rank == CityMapNames.Rank.DISTRICT)
		if box.has_area():
			taken.append(box)
			MapMarks.text(_item, words, box.position + Vector2(2.0, px * 0.9), px, color)


## A free box of [param area] near [param at]; empty if there is none. [param force] accepts
## one above pins.
func _place(at: Vector2, area: Vector2, force: bool) -> Rect2:
	for strict: bool in [true, false] if force else [true]:
		for step: Vector2 in SHIFTS:
			var box := Rect2(at - area * 0.5 + step * Vector2(area.x * 0.5, 9.0), area)
			if _clear(box) if strict else _free(box):
				return box
	return Rect2()


## A landmark: badge with its name to the right or left; only the badge if both are taken.
func _landmark(words: String, at: Vector2, icon: StringName, px: int) -> void:
	var close := _to_px.get_scale().x * 2.0 >= MapPins.BADGE_FROM
	var half := Vector2(5, 5) if close else Vector2(2.6, 2.6)
	var spot := Rect2(at - half, half * 2.0)
	if not _clear(spot):
		return
	taken.append(spot)
	if close:
		MapMarks.badge(_item, at, 4.6, icon, MapPalette.TEXT)
	else:
		_item.draw_circle(at, 2.6, MapPalette.HALO, true, -1.0, true)
		_item.draw_circle(at, 1.7, MapPalette.TEXT, true, -1.0, true)
	_beside(words, at, 6.5 if close else 4.0, px, MapPalette.TEXT)


## Writes [param words] right or left of [param at], [param gap] pixels away.
func _beside(words: String, at: Vector2, gap: float, px: int, color: Color) -> void:
	var wide := MapMarks.width(words, px)
	for left: float in [gap, -gap - wide]:
		var box := Rect2(at + Vector2(left, -px * 0.6), Vector2(wide, px * 1.2))
		if _clear(box):
			taken.append(box)
			MapMarks.text(_item, words, at + Vector2(left, px * 0.36), px, color)
			return


## Names of the subway stations.
func _stations(data: CityMapData) -> void:
	for p: Dictionary in data.places:
		if p["kind"] == &"metro" and not MapPins.hidden.get(&"metro", false):
			_beside(str(p["name"]), _to_px * (p["at"] as Vector2), 7.5, 6, STATION)


func _streets(data: CityMapData) -> void:
	var view := _area.grow(-12.0)
	for wanted: int in range(CityMapShapes.STREETS.size() - 1, -1, -1):
		for i: int in range(0, data.stretches.size(), 5):
			var street := int(data.stretches[i])
			var words := data.names[street]
			if words.is_empty() or CityMapShapes.row_of(data.classes[street]) != wanted:
				continue
			var a := _to_px * Vector2(data.stretches[i + 1], data.stretches[i + 2])
			var b := _to_px * Vector2(data.stretches[i + 3], data.stretches[i + 4])
			var part := inside(a, b, view)
			if part.size() == 2:
				_along(words, part[0], part[1], wanted)


## Writes [param words] in the middle of the pixels [param a] to [param b], never upside down.
func _along(words: String, a: Vector2, b: Vector2, row: int) -> void:
	var big := row == CityMapShapes.STREETS.size() - 1
	var px := 7 if big else 6
	var wide := MapMarks.width(words, px)
	if a.distance_to(b) < wide * 1.15:
		return
	var turn := (b - a).angle()
	if turn > PI * 0.5 - 0.02 or turn <= -PI * 0.5 - 0.02:
		turn = wrapf(turn + PI, -PI, PI)
	var middle := (a + b) * 0.5
	var spots: PackedVector2Array = _spots.get(words, PackedVector2Array())
	for s: Vector2 in spots:
		if s.distance_to(middle) < REPEAT:
			return
	var reach := (Vector2(wide, px).rotated(turn).abs()).max(Vector2(wide, -px).rotated(turn).abs())
	var box := Rect2(middle - reach * 0.5, reach)
	if not _clear(box):
		return
	taken.append(box)
	spots.append(middle)
	_spots[words] = spots
	_item.draw_set_transform(middle, turn)
	var at := Vector2(-wide * 0.5, px * 0.35)
	if big:
		MapMarks.text(_item, words, at, px, MapPalette.NAME_DARK, MapPalette.MAIN)
	else:
		MapMarks.text(_item, words, at, px, MapPalette.TEXT)
	_item.draw_set_transform(Vector2.ZERO)


## The part of the line [param a] to [param b] inside [param box]: two points or none.
static func inside(a: Vector2, b: Vector2, box: Rect2) -> PackedVector2Array:
	var from := 0.0
	var to := 1.0
	var d := b - a
	for axis: int in 2:
		if absf(d[axis]) < 1e-6:
			if a[axis] < box.position[axis] or a[axis] > box.end[axis]:
				return PackedVector2Array()
			continue
		var t0 := (box.position[axis] - a[axis]) / d[axis]
		var t1 := (box.end[axis] - a[axis]) / d[axis]
		from = maxf(from, minf(t0, t1))
		to = minf(to, maxf(t0, t1))
	return PackedVector2Array([a + d * from, a + d * to]) if from < to else PackedVector2Array()


func _free(box: Rect2) -> bool:
	if not _area.encloses(box):
		return false
	return not taken.any(func(r: Rect2) -> bool: return r.intersects(box))


func _clear(box: Rect2) -> bool:
	return _free(box) and not pins.any(func(r: Rect2) -> bool: return r.intersects(box))
