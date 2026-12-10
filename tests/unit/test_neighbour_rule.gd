extends "res://tests/test_case.gd"
## Neighbour rule: the same building model never stands directly next to itself,
## neither from the city generator nor from the build mode filler.

const RECT := Rect2(-5, -4, 10, 8)


func _box(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	)


func _road(z: float) -> BuildingSnap.Band:
	return BuildingSnap.Band.new(Vector2(0, z), Vector2(200, z), 5.0)


func _fill(keys: Array[String], seed: int, opts: Dictionary = {}) -> Array[Dictionary]:
	var rects := {}
	for k: String in keys:
		rects[k] = RECT
	var bands: Array[BuildingSnap.Band] = [_road(0.0), _road(120.0)]
	var taken: Array[PackedVector2Array] = []
	opts["seed"] = seed
	return BuildingFiller.fill(_box(Rect2(0, 0, 200, 120)), keys, rects, bands, taken, opts)


func _twins_of(out: Array[Dictionary]) -> int:
	var keys: Array[String] = []
	var polys: Array[PackedVector2Array] = []
	for e: Dictionary in out:
		keys.append(str(e["key"]))
		polys.append(
			BuildingSnap.footprint(Vector2(float(e["x"]), float(e["z"])), float(e["rot"]), RECT)
		)
	return NeighbourIndex.count_twins(keys, polys)


func test_index_detects_neighbours() -> void:
	var idx := NeighbourIndex.new()
	idx.add("a/x", _box(Rect2(0, 0, 10, 10)))
	assert_true(idx.clashes("a/x", _box(Rect2(12, 0, 10, 10))), "direkt daneben")
	assert_false(idx.clashes("a/y", _box(Rect2(12, 0, 10, 10))), "anderes Modell")
	assert_false(idx.clashes("a/x", _box(Rect2(40, 0, 10, 10))), "weit weg")


func test_filler_never_places_twins() -> void:
	var keys: Array[String] = ["a/x", "a/y", "a/z"]
	for seed: int in 8:
		var out := _fill(keys, seed)
		assert_true(out.size() > 10, "Block gefüllt: %d" % out.size())
		assert_eq(_twins_of(out), 0, "keine gleichen Nachbarn (Seed %d)" % seed)


func test_filler_with_two_models_still_varied() -> void:
	var keys: Array[String] = ["a/x", "a/y"]
	var out := _fill(keys, 3)
	assert_true(out.size() > 8, "Block gefüllt: %d" % out.size())
	assert_eq(_twins_of(out), 0)


func test_filler_respects_existing_houses() -> void:
	var keys: Array[String] = ["a/x", "a/y"]
	var idx := NeighbourIndex.new()
	var outside := _box(Rect2(-12, 6, 10, 8))
	idx.add("a/x", outside)
	var out := _fill(keys, 5, {"twins": idx})
	for e: Dictionary in out:
		var poly := BuildingSnap.footprint(
			Vector2(float(e["x"]), float(e["z"])), float(e["rot"]), RECT
		)
		if str(e["key"]) == "a/x":
			var near := NeighbourIndex.box_of(poly).grow(NeighbourIndex.DIST - 0.01)
			assert_false(near.intersects(NeighbourIndex.box_of(outside)), "nicht neben Bestand")


func test_generator_never_places_twins() -> void:
	var b := BlockFinder.Block.new()
	b.polygon = _box(Rect2(0, 0, 90, 90))
	b.area = 8100.0
	b.area_name = "TÜRMEVIERTEL"
	var rects := {
		"hochhaeuser/schlank": Rect2(-6, -6, 12, 12),
		"hochhaeuser/breit": Rect2(-8, -6, 16, 12),
		"hochhaeuser/klein": Rect2(-5, -5, 10, 10),
	}
	for seed: int in 4:
		var out := BlockBuildingPlanner.plan(
			[b] as Array[BlockFinder.Block], rects, [] as Array[PackedVector2Array], seed
		)
		assert_true(out.size() >= 6, "Block bebaut: %d" % out.size())
		var keys: Array[String] = []
		var polys: Array[PackedVector2Array] = []
		for p: GlbPlacement in out:
			keys.append(p.group + "/" + p.model)
			polys.append(p.footprint)
		assert_eq(NeighbourIndex.count_twins(keys, polys), 0, "Seed %d" % seed)
