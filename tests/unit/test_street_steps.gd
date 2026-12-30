extends "res://tests/test_case.gd"
## Street changes on a big map: the plan from the background and the ground tiles that differ
## come to the same as working everything out at once.


## A grid of streets with enough segments for [constant RoadEditor.WIDE].
func _map() -> MapData:
	var m := MapData.new()
	m.half_extent = 600.0
	for i: int in 9:
		for k: int in 8:
			var a := Vector2(i - 4, k - 4) * 100.0
			var b := a + Vector2(0, 100)
			RoadEdit.add_polyline(m, PackedVector2Array([a, b]), "GRID")
			RoadEdit.add_polyline(
				m, PackedVector2Array([Vector2(a.y, a.x), Vector2(b.y, b.x)]), "GRID"
			)
	return m


func _store() -> RoadStore:
	var store := RoadStore.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(store)
	return store


func _settle(e: RoadEditor) -> void:
	var n := 0
	while e.is_busy() and n < 4000:
		e.process()
		OS.delay_msec(2)
		n += 1
	assert_false(e.is_busy(), "Editor wird ruhig")


func test_changes_on_a_big_map_equal_a_full_build() -> void:
	var m := _map()
	assert_true(m.segments.size() >= RoadEditor.WIDE, str(m.segments.size()))
	var store := _store()
	var e := RoadEditor.new()
	e.setup(m, BuildHistory.new(), store)
	e.apply("a", RoadEdit.set_class.bind(m, int(m.segments[3]["id"]), "MAIN"))
	assert_true(e.is_planning(), "Plan im Hintergrund")
	e.process()
	# Two more before the first is through.
	e.apply("b", RoadEdit.set_class.bind(m, int(m.segments[40]["id"]), "BOULEVARD"))
	e.process()
	e.apply("c", RoadEdit.remove_segment.bind(m, int(m.segments[20]["id"])))
	_settle(e)
	var fresh := RoadExact.Pass.new()
	fresh.plan = MapPlan.to_plan(m, GroundHeight.new())
	fresh.ground = GroundHeight.new()
	RoadExact.run(fresh)
	assert_eq(store.cells.size(), fresh.diff.size())
	for c: Vector2i in fresh.diff:
		if not RoadCellCompare.same(fresh.diff[c], store.cells.get(c, {})):
			assert_true(false, "Zelle %s weicht ab" % c)
			break
	e.shutdown()
	store.free()


func test_reading_the_plan_waits_for_it() -> void:
	var m := _map()
	var store := _store()
	var e := RoadEditor.new()
	e.setup(m, BuildHistory.new(), store)
	e.apply("a", RoadEdit.remove_segment.bind(m, int(m.segments[3]["id"])))
	assert_eq(e.plan.roads.size(), MapPlan.to_plan(m, GroundHeight.new()).roads.size())
	assert_false(e.is_planning())
	e.shutdown()
	store.free()


func test_tiles_unlike_finds_ground_and_water() -> void:
	var f := HeightField.create(Rect2(-1024, -1024, 2048, 2048))
	var old := HeightField.new()
	old.copy_from(f)
	assert_eq(f.tiles_unlike(old).size(), 0)
	f.heights[5 + 40 * f.cols] += 1.0
	var at := Vector2i(5 / HeightField.TILE, 40 / HeightField.TILE)
	assert_true(f.tiles_unlike(old).has(at))
	assert_true(f.tiles_unlike(old).size() <= 4)
