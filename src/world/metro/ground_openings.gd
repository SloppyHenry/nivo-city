class_name GroundOpenings
extends RefCounted
## Stairs that lead from the pavement below the ground: every ground mesh is cut open there
## ([method cut]), and lamps, trees, furniture and people keep away. The ramps and stairs of
## underground car parks open the ground as well ([method use_buildings]).

const NATIVE := &"MeshCutNative"
## The pavement ends this far beside the stairs, under the railing (m).
const MARGIN := 0.05
## Railing: height, half thickness and distance from the opening (m).
const RAIL_HEIGHT := 1.1
const RAIL_HALF := 0.08
## Ground beside the railing and in front of the stairs that nothing is planned on (m).
const BESIDE := 0.5
const WAY := 3.0
const SAMPLE := 1.0

static var _holes := PackedVector2Array()
static var _at: Array[Transform3D] = []
static var _map: MapData = null
## Four corners per opening of the buildings.
static var _built := PackedVector2Array()


## Takes over the stairs of [param map]; cheap if it is still the same.
static func use(map: MapData) -> void:
	if is_same(map, _map):
		return
	_map = map
	_holes.clear()
	_at.clear()
	var layout := MetroLayout.of(map)
	if layout == null:
		return
	var half := MetroLayout.OPENING * 0.5 + Vector2(MARGIN, 0.0)
	for s: MetroLayout.Shaft in layout.shafts:
		if not s.used:
			continue
		_at.append(s.xf)
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p := s.xf * Vector3(c.x * half.x, 0.0, c.y * half.y)
			_holes.append(Vector2(p.x, p.z))


## Takes over the openings of [param placed] (instead of the ones before).
static func use_buildings(placed: Array[GlbPlacement]) -> void:
	_built.clear()
	for p: GlbPlacement in placed:
		for hole: Rect2 in ParkingModels.HOLES.get("%s/%s" % [p.group, p.model], []):
			_built.append_array(BuildingOverrides.footprint_of(p.transform, hole))


static func in_buildings() -> bool:
	return not _built.is_empty()


## Middles of the openings (xz).
static func places() -> PackedVector2Array:
	var out := PackedVector2Array()
	for xf: Transform3D in _at:
		out.append(Vector2(xf.origin.x, xf.origin.z))
	return out


## What the city plan keeps free, one outline per staircase: opening, railing and the way to it.
static func outlines() -> Array[PackedVector2Array]:
	var x := MetroLayout.OPENING.x * 0.5 + MARGIN + RAIL_HALF * 2.0 + BESIDE
	var z := MetroLayout.OPENING.y * 0.5
	var ends := Vector2(-z - WAY, z + RAIL_HALF * 2.0 + BESIDE)
	var out: Array[PackedVector2Array] = []
	for xf: Transform3D in _at:
		var one := PackedVector2Array()
		for c: Vector2 in [
			Vector2(-x, ends.x), Vector2(x, ends.x), Vector2(x, ends.y), Vector2(-x, ends.y)
		]:
			var p := xf * Vector3(c.x, 0.0, c.y)
			one.append(Vector2(p.x, p.z))
		out.append(one)
	return out


## Points all over [method outlines], no further apart than [constant SAMPLE], for rules that
## only know points (parked cars, waiting taxis).
static func sample_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	for one: PackedVector2Array in outlines():
		var across := ceili(one[0].distance_to(one[1]) / SAMPLE)
		var along := ceili(one[0].distance_to(one[3]) / SAMPLE)
		for i: int in across + 1:
			for k: int in along + 1:
				var t := float(k) / along
				out.append(one[0].lerp(one[3], t).lerp(one[1].lerp(one[2], t), float(i) / across))
	return out


## [param list] without what stands on [method outlines].
static func keep_off(list: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var free := outlines()
	if free.is_empty():
		return list
	return list.filter(
		func(p: GlbPlacement) -> bool: return not GlbPlacement.overlaps(p.footprint, free)
	)


## The map's subway changed: the next [method use] reads it again.
static func forget() -> void:
	_map = null


static func count() -> int:
	return _at.size()


## Mesh arrays [param arrays] without the openings.
static func cut(arrays: Array) -> Array:
	var all := _holes + _built
	if all.is_empty() or not ClassDB.class_exists(NATIVE):
		return arrays
	return ClassDB.class_call_static(NATIVE, &"holes", arrays, all)


## Keeps the stairs and the way to them free in [param doors].
static func add_to(doors: DoorClearance) -> void:
	for xf: Transform3D in _at:
		var middle := Vector2(xf.origin.x, xf.origin.z)
		var down := Vector2(xf.basis.z.x, xf.basis.z.z)
		doors.add_zone(middle, down, MetroLayout.OPENING.x)
		doors.add_zone(middle, -down, MetroLayout.OPENING.x)


## Railing around the opening at [param xf] on three sides, from one end to the other.
static func railing(xf: Transform3D) -> PackedVector3Array:
	var x := MetroLayout.OPENING.x * 0.5 + MARGIN + RAIL_HALF
	var z := MetroLayout.OPENING.y * 0.5
	var out := PackedVector3Array()
	for p: Vector2 in [
		Vector2(-x, -z), Vector2(-x, z + RAIL_HALF), Vector2(x, z + RAIL_HALF), Vector2(x, -z)
	]:
		out.append(xf * Vector3(p.x, 0.0, p.y))
	return out


## The railings are solid for figures and cars.
static func add_solids(solids: SolidWorld) -> void:
	for xf: Transform3D in _at:
		solids.add_line(railing(xf), RAIL_HEIGHT, RAIL_HALF)


## Circles (x, z, radius) that keep people from walking into the openings.
static func points() -> PackedVector3Array:
	var out := PackedVector3Array()
	for xf: Transform3D in _at:
		for z: float in [-3.4, -1.7, 0.0, 1.7, 3.4]:
			var p := xf * Vector3(0.0, 0.0, z)
			out.append(Vector3(p.x, p.z, MetroLayout.OPENING.x * 0.5))
	return out
