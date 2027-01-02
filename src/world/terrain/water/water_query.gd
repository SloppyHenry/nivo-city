class_name WaterQuery
extends RefCounted
## The one water lookup for everything that moves (figure, car, pet; client and dedicated
## server): [method at] gives level, ground, depth and flow at a point. Rust does the work
## (`WaterQueryNative`); this class only feeds it the current map and city water.
## [member bodies] lists what is in the water right now.

const NATIVE := &"WaterQueryNative"
## Floats per sample in [method at_many].
const STRIDE := 5
## Edge above the water (m) that quay stairs lead up (Rust `swim::STAIRS`).
const STAIRS_UP := 3.5
## Bed height at the shore of the city water: just below the land layer of [WorldGround].
const CITY_EDGE := -0.38
## Lake depth of the city water (rivers get theirs from the width).
const CITY_LAKE_DEPTH := 4.0

## Bodies in the water (figures, cars, pets report themselves).
static var bodies := WaterOccupants.new()
## Counts up whenever the city water changes ([TerrainCityWater] builds its tiles again).
static var city_version := 0
## Feet of the quay stairs of the editor waters ([method WorksModels.stairs_at]).
static var stairs := PackedVector2Array()
## Ladders on the quay walls of the map ([WaterLadders]).
static var ladders: Array[Dictionary] = []

static var _native: RefCounted = null
static var _field: HeightField = null
static var _version := -1
static var _field_dirty := false
static var _city_rivers: Array[PackedVector3Array] = []
static var _city_widths := PackedFloat32Array()
static var _city_lakes: Array[PackedVector2Array] = []
## Outlines and depths of the basins last sent as one number; 0 = none.
static var _harbours := 0


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Water at [param pos] (xz of a Vector3, or a Vector2).
static func at(pos: Variant) -> WaterSample:
	var pool := HousePools.at(pos)
	if pool != null:
		return pool.sample()
	var p := _xz(pos)
	var n := _lookup()
	if n == null:
		return WaterSample.dry(0.0)
	return WaterSample.from_packed(n.call(&"sample", p))


## Packed samples ([constant STRIDE] floats each: level, bed, depth, flow x, flow z).
static func at_many(points: PackedVector2Array) -> PackedFloat32Array:
	var n := _lookup()
	if n == null:
		return HousePools.overlay(points, PackedFloat32Array())
	return HousePools.overlay(points, n.call(&"sample_many", points))


## Beds of the city water among the packed [param samples] ([method at_many]), NAN elsewhere;
## empty if none of them lies in it.
static func city_beds(samples: PackedFloat32Array) -> PackedFloat32Array:
	var n := _lookup()
	if n == null:
		return PackedFloat32Array()
	return n.call(&"city_beds", samples, WorldGround.Y_WATER)


## Mask of the water deeper than [param below] on a grid ([CityBed]); empty without the library.
static func deep_mask(
	origin: Vector2, cell: float, cols: int, rows: int, below: float
) -> PackedByteArray:
	var n := _lookup()
	if n == null:
		return PackedByteArray()
	return n.call(&"deep_mask", origin, cell, cols, rows, below)


## Surface of the sea in the map cells [param cells] at height [param y]: [triangles over the wet
## cells, triangles of the strip under the banks, one place per [param spot]² cells]; empty
## without the library.
static func sea_sheet(cells: Rect2i, y: float, spot: int) -> Array[PackedVector3Array]:
	var n := _lookup()
	if n == null:
		return []
	return n.call(&"sea_sheet", cells, y, spot)


## Areas outside the map over which the sea at its border goes on, [param reach] m far; they
## begin [param inset] m inside it.
static func sea_beyond(reach: float, inset: float = 0.0) -> Array[Rect2]:
	var n := _lookup()
	if n == null:
		return []
	return n.call(&"sea_beyond", reach, inset)


## The lookup itself for other Rust classes ([BoatPhysics], [BoatDesk]); null without the library.
static func native() -> RefCounted:
	return _lookup()


## true if the current world has any water at all.
static func has_water() -> bool:
	var n := _lookup()
	return n != null and bool(n.call(&"has_water"))


## Map from the editor (or a loaded editor map); null takes it away.
static func use_field(f: HeightField) -> void:
	_field = f
	_version = -1
	_field_dirty = true


## Like [method use_field], but only if [param f] is not in use yet (cheap to ask often).
static func follow(f: HeightField) -> void:
	if f != _field:
		use_field(f)


## The height grid changed (sculpting): the lookup reads it again on the next query.
static func field_changed() -> void:
	_field_dirty = true


## City water of the world map ([WorldGround]): rivers (with map heights) and lakes.
static func use_city(data: Dictionary, min_width: float) -> void:
	_city_rivers.clear()
	_city_widths.clear()
	_city_lakes.clear()
	for r: Dictionary in data.get("rivers", []):
		var line := PackedVector3Array()
		for p: Array in r["points"]:
			line.append(Vector3(float(p[0]), float(p[2]) if p.size() > 2 else 0.0, float(p[1])))
		_city_rivers.append(line)
		_city_widths.append(maxf(float(r.get("width", min_width)), min_width))
	for lake: Dictionary in data.get("lakes", []):
		var poly := PackedVector2Array()
		for p: Array in lake["polygon"]:
			poly.append(Vector2(float(p[0]), float(p[1])))
		_city_lakes.append(poly)
	city_version += 1
	_push_city()


## Surfaces of the city rivers near [param area] ([method HarbourMesh.bands]).
static func city_bands(area: Rect2) -> Array[PackedVector2Array]:
	return HarbourMesh.bands(_city_rivers, _city_widths, area)


## Height at which water of [param level] is drawn: map water [constant TerrainMesh.SINK]
## lower, the city water at its one level. Maps of the editor have both, so each water decides.
static func drawn_at(level: float) -> float:
	return level if is_equal_approx(level, WorldGround.Y_WATER) else level - TerrainMesh.SINK


## Height of the drawn surface at [param pos] over water of [param level], in a house pool too.
static func surface_at(pos: Vector3, level: float) -> float:
	return level if HousePools.at(pos) != null else drawn_at(level)


## true if the world map brought rivers or lakes ([method use_city]).
static func has_city_water() -> bool:
	return not _city_rivers.is_empty() or not _city_lakes.is_empty()


## Runs [param work] with all of the city water, also where the ground of the map lies over it
## (that is land for everybody else). For what draws the city water itself: it must not depend
## on which map is in use at that moment.
static func with_covered(work: Callable) -> void:
	var n := _lookup()
	if n != null:
		n.call(&"set_covered", true)
	work.call()
	if n != null:
		n.call(&"set_covered", false)


## Forgets map and city water (world closed).
static func reset() -> void:
	_field = null
	_city_rivers.clear()
	_city_widths.clear()
	_city_lakes.clear()
	_native = null
	_harbours = 0
	HousePools.clear()
	bodies.clear()
	stairs.clear()
	ladders = []


static func _lookup() -> RefCounted:
	if _native == null:
		if not available():
			return null
		_native = ClassDB.instantiate(NATIVE) as RefCounted
		_push_city()
		_field_dirty = true
	if _field != null and (_field_dirty or _field.waters.version != _version):
		_push_field()
	elif _field == null and _field_dirty:
		_native.call(
			&"set_field", PackedFloat32Array(), PackedByteArray(), Vector2i.ZERO, Vector2.ZERO, 1.0
		)
		_native.call(&"set_rivers", [] as Array[PackedFloat32Array])
		_native.call(&"set_lakes", PackedInt32Array(), PackedFloat32Array())
		_native.call(&"set_works", [] as Array[PackedFloat32Array])
		_push_harbours(HarbourBasins.new())
		_field_dirty = false
	return _native


## true within [param reach] m (xz) of quay stairs: one may climb out higher there.
static func near_stairs(pos: Vector3, reach := 3.0) -> bool:
	for s: Vector2 in stairs:
		if s.distance_squared_to(Vector2(pos.x, pos.z)) <= reach * reach:
			return true
	return false


## Everything that helps out of the water: x, z, height (m) above the water it leads up to.
static func ways_out() -> PackedVector3Array:
	var out := PackedVector3Array()
	for s: Vector2 in stairs:
		out.append(Vector3(s.x, s.y, STAIRS_UP))
	for l: Dictionary in ladders:
		var at: Vector2 = l["at"]
		out.append(Vector3(at.x, at.y, float(l["krone"]) - float(l["pegel"]) + 0.5))
	return out


static func _push_city() -> void:
	if _native == null:
		return
	_native.call(
		&"set_city", _city_rivers, _city_widths, _city_lakes, WorldGround.Y_WATER, CITY_EDGE
	)


static func _push_field() -> void:
	var f := _field
	_native.call(&"set_field", f.heights, f.water, Vector2i(f.cols, f.rows), f.origin, f.cell)
	_native.call(&"set_rivers", f.waters.rivers)
	var cells := PackedInt32Array()
	var levels := PackedFloat32Array()
	var bodies_with_cells: Array[Dictionary] = []
	bodies_with_cells.append_array(f.waters.lakes)
	bodies_with_cells.append_array(f.waters.works.list)
	for l: Dictionary in bodies_with_cells:
		var zs: PackedInt32Array = l.get("zellen", PackedInt32Array())
		for c: int in zs:
			cells.append(c)
			levels.append(float(l["pegel"]))
	_native.call(&"set_lakes", cells, levels)
	_native.call(&"set_works", f.waters.works.packed())
	_push_harbours(f.waters.harbours)
	ladders = f.waters.works.ladders
	stairs = PackedVector2Array()
	for w: Dictionary in f.waters.works.list:
		var at: Variant = WorksModels.stairs_at(w)
		if at is Vector2:
			stairs.append(at)
	_version = f.waters.version
	_field_dirty = false


## Harbour basins change the city water of the map ([TerrainCityWater] builds its tiles again).
static func _push_harbours(h: HarbourBasins) -> void:
	var shape := 0 if h.is_empty() else hash([h.outlines(), h.depths()])
	if shape == 0 and _harbours == 0:
		return
	if shape != _harbours:  # the field is sent often, mostly with the same basins
		city_version += 1
	_harbours = shape
	_native.call(&"set_harbours", h.outlines(), h.depths(), WorldGround.Y_WATER)


static func _xz(pos: Variant) -> Vector2:
	if pos is Vector3:
		var v: Vector3 = pos
		return Vector2(v.x, v.z)
	return pos as Vector2
