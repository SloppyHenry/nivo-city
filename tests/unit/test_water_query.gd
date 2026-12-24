extends "res://tests/test_case.gd"
## The one water lookup ([WaterQuery]): city water of the world map, editor rivers, lakes,
## basins, and the list of bodies in the water.


func after_each() -> void:
	WaterQuery.reset()


func _city() -> Dictionary:
	return {
		"rivers": [{"width": 40, "points": [[0, 0, 10], [200, 0, 9]]}],
		"lakes": [{"polygon": [[-50, 450], [50, 450], [50, 550], [-50, 550]]}],
	}


func test_native_present() -> void:
	assert_true(WaterQuery.available(), "WaterQueryNative geladen (tools/native_build.sh)")


func test_city_river_has_depth_and_flow() -> void:
	WaterQuery.use_city(_city(), 8.0)
	var s := WaterQuery.at(Vector3(100, 5, 0))
	assert_true(s.wet(), "Mitte des Flusses ist nass")
	assert_almost_eq(s.level, WorldGround.Y_WATER, 0.001)
	assert_true(s.depth > 1.5, "Tiefe in der Mitte: %.2f" % s.depth)
	assert_true(s.flow.x > 0.1, "Strömung flussab: %s" % s.flow)
	assert_false(WaterQuery.at(Vector2(100, 40)).wet(), "Ufer trocken")
	assert_true(WaterQuery.at(Vector2(0, 500)).depth > 3.0, "See tief")
	assert_true(WaterQuery.has_water())


func test_editor_river_and_basin() -> void:
	var f := HeightField.create(Rect2(0, 0, 512, 256))
	f.heights.fill(5.0)
	var r := PackedFloat32Array()
	for x: int in [20, 250, 490]:
		r.append_array(PackedFloat32Array([x, 128.0, 12.0, 2.0, 4.0]))
	f.waters.add_river(r)
	WaterQuery.use_field(f)
	var s := WaterQuery.at(Vector2(250, 128))
	assert_almost_eq(s.level, 4.0, 0.01)
	assert_almost_eq(s.depth, 2.0, 0.05)
	assert_false(WaterQuery.at(Vector2(250, 30)).wet())
	var many := WaterQuery.at_many(PackedVector2Array([Vector2(250, 128), Vector2(250, 30)]))
	assert_eq(many.size(), 2 * WaterQuery.STRIDE)


## The city river runs on below the hills of a map: land there, for the lookup and for whoever
## asks many points. What draws the city water sees all of it, whatever map is in use.
func test_city_water_below_the_ground_is_land() -> void:
	WaterQuery.use_city(_city(), 8.0)
	var spots := PackedVector2Array([Vector2(40, 0), Vector2(160, 0)])
	var before := WaterQuery.at_many(spots)
	var f := HeightField.create(Rect2(-64, -64, 384, 128))
	for i: int in f.heights.size():
		f.heights[i] = 6.0 if i % f.cols > f.cols / 2 else 0.0
	WaterQuery.use_field(f)
	assert_true(WaterQuery.at(spots[0]).wet(), "Gelände 0: Wasser wie bisher")
	var hill := WaterQuery.at(spots[1])
	assert_false(hill.wet(), "unter dem Hügel ist Land")
	assert_almost_eq(hill.bed, 6.0, 0.01)
	var drawn: Array[PackedFloat32Array] = []
	WaterQuery.with_covered(func() -> void: drawn.append(WaterQuery.at_many(spots)))
	assert_eq(drawn[0], before, "Bett und Öffnungen wie ohne Karte")
	assert_false(WaterQuery.at(spots[1]).wet(), "danach wieder Land")


func test_occupants_enter_and_leave() -> void:
	var o := WaterOccupants.new()
	var seen: Array[String] = []
	o.entered.connect(func(_b: Object, _p: Vector3, _v: Vector3) -> void: seen.append("rein"))
	o.left.connect(func(_b: Object, _p: Vector3) -> void: seen.append("raus"))
	o.dived.connect(
		func(_b: Object, u: bool, _p: Vector3) -> void: seen.append("ab" if u else "auf")
	)
	var body := RefCounted.new()
	o.report(body, Vector3.ZERO, Vector3.ONE, 0.5, 0.0)
	o.report(body, Vector3.ZERO, Vector3.ONE, 1.9, 0.0, true)
	assert_eq(o.count(), 1)
	assert_eq(o.entries()[0].immersion, 1.9)
	o.report(body, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0)
	assert_eq(seen, ["rein", "ab", "raus"] as Array[String])
	assert_eq(o.count(), 0)
