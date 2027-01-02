class_name CityMapData
extends RefCounted
## The city seen from above for every map in the game ([NaviMap], [Minimap], [TaxiMap]): built
## once per world from the street plan, the houses and the map file, so own maps work alike.
## Rust (`CityMapNative`) makes the shapes; [CityMapSurface] draws them, [CityMapLabels] and
## [MapPins] what stands on them.

const NATIVE := &"CityMapNative"
## Free ground around the city (m).
const MARGIN := 300.0
## Cells of the water picture: at least this large (m), at most so many along a side.
const WATER_CELL := 4.0
const WATER_SIDE := 1024.0
## Range of the distance to the shore (m).
const REACH := 40.0
## Shortest straight stretch that can carry a street name (m).
const NAME_LEAST := 30.0

## Extent of the streets and houses.
var bounds := Rect2()
## In drawing order: ground, (water), green, houses with height or flat, streets.
var ground: ArrayMesh = null
var base: ArrayMesh = null
var houses: ArrayMesh = null
var houses_flat: ArrayMesh = null
var city: ArrayMesh = null
var water: ImageTexture = null
var water_box := Rect2()
## Every street: middle line, class and name.
var streets: Array[PackedVector2Array] = []
var classes := PackedInt32Array()
var names := PackedStringArray()
## Straight stretches for names: five floats each (street, x0, z0, x1, z1).
var stretches := PackedFloat32Array()
## Subway: {line: PackedVector2Array, color}.
var metro: Array[Dictionary] = []
## Names on the map: {name, at, rank} ([CityMapNames]).
var labels: Array[Dictionary] = []
## Marked places: {kind, name, at, art} ([MapPins]).
var places: Array[Dictionary] = []


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## The map of [param plan] with [param houses] and [param trees]; [param map] may be null, as may
## the street network [param graph] ([CityMapGaps]).
static func of(
	plan: StreetPlanData,
	houses: Array[GlbPlacement] = [],
	trees: Array[GlbPlacement] = [],
	map: MapData = null,
	graph: StreetGraph = null
) -> CityMapData:
	var out := CityMapData.new()
	if plan == null or not available():
		return out
	var gaps := CityMapGaps.new(plan, graph)
	out._read_streets(plan, gaps, map)
	out._measure(houses)
	var shapes := CityMapShapes.new(plan, map, out, gaps)
	out.ground = shapes.ground()
	out.base = shapes.base(trees)
	out.houses = shapes.houses(houses, true)
	out.houses_flat = shapes.houses(houses, false)
	out.city = shapes.streets()
	out._read_water()
	out.stretches = ClassDB.class_call_static(NATIVE, &"straights", out.streets, NAME_LEAST)
	CityMapNames.fill(out, plan, houses, map)
	return out


## Solids of the world, set with [method drop_empty_berths].
var solids: RefCounted = null


## Takes the marks from berths where no boat can lie (the same test that places the boats).
func drop_empty_berths(map: MapData, world_solids: RefCounted) -> void:
	solids = world_solids
	if map == null:
		return
	var usable := Array(BoatBerths.of(map, solids))
	places = places.filter(
		func(p: Dictionary) -> bool:
			return (
				p["kind"] != &"boot"
				or usable.any(
					func(v: Vector3) -> bool: return Vector2(v.x, v.y).distance_to(p["at"]) < 0.1
				)
			)
	)


## Marks more places ({kind, name, at, art}); they show on every map.
func add_places(list: Array[Dictionary]) -> void:
	places.append_array(list)


## Places of [param list] ({x, z, name}) as [param kind].
func add_spots(kind: StringName, list: Array) -> void:
	for s: Variant in list:
		if s is Dictionary and s.has("x") and s.has("z"):
			var at := Vector2(float(s["x"]), float(s["z"]))
			places.append({"kind": kind, "name": str(s.get("name", "")), "at": at})


func _read_streets(plan: StreetPlanData, gaps: CityMapGaps, map: MapData) -> void:
	StreetNames.fill_plan(plan, map)
	var eng := MapWords.english()
	for r: StreetPlanData.Poly in plan.roads:
		if r.cls >= 0 and r.points.size() >= 2:
			for line: PackedVector2Array in gaps.built(flat(r.points), r.cls):
				streets.append(line)
				classes.append(r.cls)
				names.append(StreetNames.display(r.name, r.name_en, eng))


func _measure(houses: Array[GlbPlacement]) -> void:
	var first := true
	for s: PackedVector2Array in streets:
		for p: Vector2 in s:
			bounds = Rect2(p, Vector2.ZERO) if first else bounds.expand(p)
			first = false
	for h: GlbPlacement in houses:
		var p := Vector2(h.transform.origin.x, h.transform.origin.z)
		bounds = Rect2(p, Vector2.ZERO) if first else bounds.expand(p)
		first = false


func _read_water() -> void:
	if not WaterQuery.has_water():
		return
	var box := bounds.grow(MARGIN)
	var cell := maxf(WATER_CELL, maxf(box.size.x, box.size.y) / WATER_SIDE)
	var cols := ceili(box.size.x / cell)
	var rows := ceili(box.size.y / cell)
	var mask: PackedByteArray = WaterQuery.native().call(
		&"wet_mask", box.position, cell, cols, rows
	)
	if mask.count(1) == 0:
		return
	var bytes: PackedByteArray = ClassDB.class_call_static(
		NATIVE, &"shore", mask, cols, rows, cell, REACH
	)
	var img := Image.create_from_data(cols, rows, false, Image.FORMAT_L8, bytes)
	water = ImageTexture.create_from_image(img)
	water_box = Rect2(box.position, Vector2(cols, rows) * cell)


## [param points] without their heights.
static func flat(points: Array[Vector3]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector3 in points:
		out.append(Vector2(p.x, p.z))
	return out
