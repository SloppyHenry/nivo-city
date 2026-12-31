extends "res://tests/test_case.gd"
## Grass grows only on green ground (parks, front gardens, meadows, planted medians): none on
## streets, squares, in houses and between high-rises ([CityGround], card 434).

const TestFree := preload("res://tests/unit/test_free_streets.gd")
## Radius of one probe and most tufts in it.
const REACH := 40.0
const MOST := 10000


func _cities() -> Dictionary:
	if not ClassDB.class_exists(CityGround.NATIVE):
		return {}
	return {"Neontal": TestFree._city(""), "Teststadt": TestFree._city(TestTownMap.save())}


func _tufts(field: RefCounted, at: Vector2) -> Array[Vector2]:
	var rows: PackedFloat32Array = field.call(&"tufts", at, REACH, MOST)
	var out: Array[Vector2] = []
	for i: int in range(0, rows.size(), 12):
		out.append(Vector2(rows[i + 3], rows[i + 11]))
	return out


func test_no_tuft_on_streets_paving_or_houses() -> void:
	var cities := _cities()
	for name: String in cities:
		var c: TestFree.City = cities[name]
		var g := c.plan.ground
		assert_eq(g.rings.size(), g.bases.size(), name + ": ein Boden je Block")
		assert_true(g.bases.count(CityGround.Kind.SLABS) > 0, name + ": gepflasterte Blöcke")
		var walls := FootprintGrid.from([], c.plan.placements)
		var field := g.field(c.plan.placements)
		var total := 0
		for ring: PackedVector2Array in g.rings:
			for p: Vector2 in _tufts(field, BuildingOverrides.centroid_of(ring)):
				total += 1
				var at := Vector3(p.x, 0.0, p.y)
				assert_false(c.cover.on_road(at, 0.05), "%s: Gras auf der Straße %v" % [name, p])
				assert_false(
					c.cover.touches(StreetCover.Layer.WALK, at, 0.05),
					"%s: Gras auf dem Gehweg %v" % [name, p]
				)
				assert_false(walls.blocks(Vector3(p.x, 0.5, p.y)), "%s: im Haus %v" % [name, p])
		assert_true(total > 100, "%s: %d Büschel auf Grünflächen" % [name, total])


## The base of a block decides: paved ones have no grass at all, lawns do.
func test_paved_blocks_stay_bare() -> void:
	var cities := _cities()
	for name: String in cities:
		var g: CityGround = (cities[name] as TestFree.City).plan.ground
		var field := g.field([])
		for i: int in g.rings.size():
			if g.bases[i] != CityGround.Kind.SLABS:
				continue
			for p: Vector2 in _tufts(field, BuildingOverrides.centroid_of(g.rings[i])):
				if Geometry2D.is_point_in_polygon(p, g.rings[i]):
					assert_true(int(field.call(&"grass_at", p)) != 0 and _strip(g, p), str(p))


## Is [param p] on a planted median?
static func _strip(g: CityGround, p: Vector2) -> bool:
	for i: int in range(0, g.strips.size(), 6):
		var a := Vector2(g.strips[i], g.strips[i + 1])
		var b := Vector2(g.strips[i + 2], g.strips[i + 3])
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= g.strips[i + 4]:
			return true
	return false


## The plan cache keeps the ground (the editor preview and the game show the same).
func test_ground_survives_the_plan_cache() -> void:
	var cities := _cities()
	for name: String in cities:
		var g: CityGround = (cities[name] as TestFree.City).plan.ground
		var back := CityGround.decode(g.encode())
		assert_true(back != null and back.rings == g.rings and back.bases == g.bases, name)
		assert_true(back.paved == g.paved and back.strips == g.strips, name)
	assert_true(CityGround.decode({"rings": []}) == null, "unvollständig")


## What the map editor painted over a block counts from the start, not only after a change.
func test_painted_districts_pave_the_loaded_city() -> void:
	if not ClassDB.class_exists(CityGround.NATIVE):
		return
	var g: CityGround = TestFree._city("").plan.ground
	var painted := MapSource.districts(MapSource.LEGACY_PLAN)
	assert_true(painted.size() >= 4, "Chinatown is painted as old town")
	for d: Dictionary in painted:
		for i: int in g.rings.size():
			if Geometry2D.is_point_in_polygon(Vector2(float(d["x"]), float(d["z"])), g.rings[i]):
				assert_eq(g.bases[i], CityGround.Kind.SLABS, "%s at %s" % [d["name"], d["x"]])
