class_name WalkDecks
extends RefCounted
## Floors above the water that are no streets: a pier, a gangway, the decks of a ship. Flat
## or sloping rectangles, the same on server and clients; [method AvatarSwim.ground_at] asks
## here first.

## Highest step (m) up onto a deck.
const STEP_UP := 0.6


## One rectangle: [member rect] in the xz plane of [member to_local], [member back] high at
## its smaller and [member front] at its larger z.
class Deck:
	extends RefCounted
	var to_local := Transform3D.IDENTITY
	var rect := Rect2()
	var back := 0.0
	var front := 0.0
	var base := 0.0


static var _decks: Array[Deck] = []
## Around all decks (xz); nothing is asked outside.
static var _bounds := Rect2()


static func clear() -> void:
	_decks.clear()
	_bounds = Rect2()


## Adds [param rect] of the model at [param xf] (only turned around y).
static func add(xf: Transform3D, rect: Rect2, back: float, front: float) -> void:
	var d := Deck.new()
	d.to_local = xf.affine_inverse()
	d.rect = rect
	d.back = back
	d.front = front
	d.base = xf.origin.y
	for x: float in [rect.position.x, rect.end.x]:
		for z: float in [rect.position.y, rect.end.y]:
			var p := xf * Vector3(x, 0.0, z)
			var at := Rect2(p.x - 0.1, p.z - 0.1, 0.2, 0.2)
			_bounds = at if not _bounds.has_area() else _bounds.merge(at)
	_decks.append(d)


## Highest deck, or level of a car park, at (x, z) that feet at [param near] can step onto; NAN
## without one.
static func height_at(x: float, z: float, near: float) -> float:
	var best := ParkingDecks.height_at(x, z, near)
	if not _bounds.has_point(Vector2(x, z)):
		return best
	for d: Deck in _decks:
		var p := d.to_local * Vector3(x, 0.0, z)
		if not d.rect.has_point(Vector2(p.x, p.z)):
			continue
		var t := (p.z - d.rect.position.y) / d.rect.size.y
		var y := d.base + lerpf(d.back, d.front, t)
		if y <= near + STEP_UP and not y <= best:
			best = y
	return best
