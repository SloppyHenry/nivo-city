extends "res://tests/test_case.gd"
## ParkPlanner: lamps and benches along the path, nothing on the path, everything
## in the park, no overlap.


func _rects() -> Dictionary:
	var r := {}
	for key: String in ParkPlanner.models():
		r[key] = Rect2(-0.5, -0.5, 1, 1)
	return r


func _plan() -> Array[GlbPlacement]:
	var park := PackedVector2Array(
		[Vector2(0, 0), Vector2(100, 0), Vector2(100, 80), Vector2(0, 80)]
	)
	var path := PackedVector2Array([Vector2(0, 40), Vector2(100, 40)])
	return ParkPlanner.plan(
		[park] as Array[PackedVector2Array],
		[path] as Array[PackedVector2Array],
		_rects(),
		[] as Array[PackedVector2Array],
		7
	)


func _count(out: Array[GlbPlacement], model: String) -> int:
	var n := 0
	for p: GlbPlacement in out:
		if p.group + "/" + p.model == model:
			n += 1
	return n


func test_lamps_and_benches_along_path() -> void:
	var out := _plan()
	assert_eq(_count(out, ParkPlanner.LAMP), 4, "100 m Weg -> 4 Laternen")
	assert_eq(_count(out, ParkPlanner.BENCH), 2, "Bank jede zweite Laterne")
	var trees := 0
	for key: String in ParkPlanner.TREES:
		trees += _count(out, key)
	assert_true(trees > 15, "Bäume")


func test_inside_park_and_free() -> void:
	var out := _plan()
	# The planner lets 0.001 m² stick out: at a turned corner that is up to 0.045 m.
	var area := Rect2(0, 0, 100, 80).grow(0.05)
	var taken: Array[PackedVector2Array] = []
	for p: GlbPlacement in out:
		for v: Vector2 in p.footprint:
			assert_true(area.has_point(v), "im Park")
			assert_true(absf(v.y - 40.0) > 1.0, "nicht auf dem Weg")
		assert_true(not GlbPlacement.overlaps(p.footprint, taken), "frei")
		taken.append(p.footprint)


## The city park of Neontal lies in one block with the Bahnhofsviertel and is planted anyway.
func test_the_city_park_is_furnished() -> void:
	var out := CityBuildings.plan_parks(CityBuildings.PLAN, [] as Array[GlbPlacement])
	var plan := PlanBasis.of(CityBuildings.PLAN).plan
	var area := ParkPlanner.area_rect(plan, "STADTPARK")
	assert_true(_count(out, ParkPlanner.LAMP) > 30, "Laternen an den Wegen")
	assert_true(_count(out, ParkPlanner.BENCH) > 10, "Bänke an den Wegen")
	for key: String in ParkPlanner.FEATURES:
		assert_true(_count(out, key) > 0, key)
	for p: GlbPlacement in out:
		assert_true(GlbPlacement.outside_area(p.footprint, area) < 0.01, p.model + " im Park")


## Back houses fill the inside of a block, but not the park in it; houses along the street stay.
func test_no_back_houses_in_the_park() -> void:
	var plan := PlanBasis.of(CityBuildings.PLAN).plan
	var area := ParkPlanner.area_rect(plan, "STADTPARK")
	var all: Array[GlbPlacement] = []
	for spot: Array in [
		["hinterhoefe", Vector2(-316, 253)],
		["bahnhofsviertel", Vector2(-330, 187)],
		["hinterhoefe", Vector2(0, 253)],
	]:
		var p := GlbPlacement.new()
		p.group = spot[0]
		p.footprint = ParkPlanner.rect_polygon(Rect2(spot[1] - Vector2(5, 5), Vector2(10, 10)))
		all.append(p)
	assert_eq(ParkAreas.clear(plan, all), [all[1], all[2]] as Array[GlbPlacement])
	for p: GlbPlacement in CityBuildings.plan_all(CityBuildings.PLAN):
		if p.group == ParkAreas.BACK_GROUP:
			assert_true(GlbPlacement.outside_area(p.footprint, area) > 1.0, "Hinterhaus im Park")


## Every park lantern takes part in the street lamps' light, at the height of its bulb.
func test_park_lanterns_give_light() -> void:
	var out := _plan()
	var points := KitLamps.points(out)
	assert_eq(points.size(), _count(out, ParkPlanner.LAMP))
	var budget := LightBudget.new()
	budget.setup([Vector3.ZERO] as Array[Vector3], [Color.WHITE] as Array[Color])
	KitLamps.light(budget, out)
	assert_eq(budget._sources.size(), points.size() + 1)
	assert_eq(budget._heights[0], LightBudget.LIGHT_HEIGHT)
	assert_eq(budget._heights[-1], KitLamps.HEIGHT)
	budget.free()
