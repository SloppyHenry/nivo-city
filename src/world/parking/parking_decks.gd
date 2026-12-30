class_name ParkingDecks
extends RefCounted
## Levels, ramps and stairs of the car parks on the map, the same on server and clients: floors
## above each other ([method height_at]), walls ([method raise]) and what they hide from a camera
## ([method free_share]). The shapes are in Rust (`decks/`), no model has to be loaded.

const NATIVE := &"DeckFieldNative"
## Highest step up onto a floor and deepest one down (m), for people and for wheels.
const STEP_UP := 0.6
const WHEEL_UP := 0.5
const STEP_DOWN := 2.0
## Half thickness of a wall (m).
const HALF := 0.02
## Ramps, pillars and fences reach this far beyond the outline of an airport building (m).
const AROUND := 50.0
const BARRIER := HouseFurniture.BARRIER

static var _field: RefCounted = null
## Around all sites (xz); nothing is asked outside.
static var _bounds: Array[Rect2] = []


## Whether [param p] brings floors or walls along: a car park or a part of an airport.
static func has(p: GlbPlacement) -> bool:
	return ParkingModels.is_site(p) or AirportModels.has_decks(p.group + "/" + p.model)


## Takes over the car parks among [param placed] and makes their walls solid.
static func raise(solids: SolidWorld, placed: Array[GlbPlacement]) -> void:
	_field = null
	_bounds.clear()
	if not ClassDB.class_exists(NATIVE):
		return
	for p: GlbPlacement in placed:
		if not has(p):
			continue
		if _field == null:
			_field = ClassDB.instantiate(NATIVE) as RefCounted
		if _field.call(&"add", "%s/%s" % [p.group, p.model], p.transform):
			_add_bounds(p)
	if _field == null or solids == null:
		return
	solids.add_walls(_field.call(&"walls") as Array, HALF)
	for p: GlbPlacement in placed:
		if ParkingModels.is_site(p):
			_add_things(solids, "%s/%s" % [p.group, p.model], p.transform)


## An airport is one plot, whatever it is put together from.
static func _add_bounds(p: GlbPlacement) -> void:
	var box := GlbPlacement.bounds(p.footprint).grow(1.0)
	if ParkingModels.is_site(p):
		_bounds.append(box)
		return
	box = box.grow(AROUND)
	for i: int in _bounds.size():
		if _bounds[i].intersects(box):
			_bounds[i] = _bounds[i].merge(box)
			return
	_bounds.append(box)


## Hedges, lamps, machines and the like of the site [param model] at [param xf].
static func _add_things(solids: SolidWorld, model: String, xf: Transform3D) -> void:
	var list := things(model)
	for key: String in list:
		var part := key.get_slice("/", 1)
		if HouseFurniture.PASSABLE.any(func(n: String) -> bool: return part.begins_with(n)):
			continue
		var at: Array[Transform3D] = []
		for place: Transform3D in list[key]:
			at.append(xf * place)
		# The boom of a barrier only blocks while it is down ([ParkingSiteView]).
		var pieces := HouseFurniture.BARRIER_PIECES if part.begins_with(BARRIER) else -1
		solids.add_models(key, at, pieces)


## Outdoor things of the site [param model] in its own frame: "group/name" -> their places.
static func things(model: String) -> Dictionary:
	if not ClassDB.class_exists(NATIVE):
		return {}
	return ClassDB.class_call_static(NATIVE, &"things", model)


## Whether (x, z) is on the plot of a car park.
static func covers(at: Vector2) -> bool:
	for box: Rect2 in _bounds:
		if box.has_point(at):
			return true
	return false


## Highest floor at (x, z) that somebody at height [param near] can step onto or drop to; NAN
## without one. [param near] = INF: the topmost one.
static func height_at(x: float, z: float, near: float, up: float = STEP_UP) -> float:
	if _field == null or not covers(Vector2(x, z)):
		return NAN
	if near == INF:
		return _field.call(&"height", x, z, 0.0, INF, INF)
	return _field.call(&"height", x, z, near, up, STEP_DOWN)


## Share of the way from [param from] to [param to] without a wall or floor in between.
static func free_share(from: Vector3, to: Vector3) -> float:
	if _field == null or not covers(Vector2(from.x, from.z)):
		return 1.0
	return _field.call(&"free_share", from, to)
