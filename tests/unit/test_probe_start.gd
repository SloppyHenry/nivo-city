extends "res://tests/test_case.gd"
## "Hier starten": car on a street close by, otherwise on foot; water or buildings move the start
## to the nearest valid point.


func _street(at: Vector2) -> Callable:
	return func(p: Vector2) -> Dictionary:
		return {"pos": Vector2(p.x, at.y), "dir": Vector2(1.0, 0.0)}


func test_on_a_street_in_the_car() -> void:
	var never := func(_p: Vector2) -> bool: return false
	var s := ProbeStart.choose(Vector2(10.0, 5.0), never, _street(Vector2(0.0, 0.0)))
	assert_eq(s["kind"], ProbeStart.Kind.CAR)
	assert_eq(s["pos"], Vector2(10.0, 0.0))
	assert_almost_eq(float(s["yaw"]), PI / 2.0, 0.001, "in Fahrtrichtung")
	assert_false(s["moved"])


func test_away_from_streets_on_foot() -> void:
	var never := func(_p: Vector2) -> bool: return false
	var s := ProbeStart.choose(Vector2(10.0, 80.0), never, _street(Vector2(0.0, 0.0)))
	assert_eq(s["kind"], ProbeStart.Kind.FOOT)
	assert_eq(s["pos"], Vector2(10.0, 80.0))
	var none := func(_p: Vector2) -> Dictionary: return {}
	assert_eq(ProbeStart.choose(Vector2.ZERO, never, none)["kind"], ProbeStart.Kind.FOOT)


func test_water_or_house_moves_to_nearest_valid_point() -> void:
	var lake := func(p: Vector2) -> bool: return p.length() < 30.0
	var none := func(_p: Vector2) -> Dictionary: return {}
	var s := ProbeStart.choose(Vector2.ZERO, lake, none)
	assert_true(s["moved"])
	var pos: Vector2 = s["pos"]
	assert_true(pos.length() >= 30.0 and pos.length() < 30.0 + ProbeStart.STEP + 0.01, str(pos))


func test_checks_on_a_real_field() -> void:
	var f := HeightField.create(Rect2(-200.0, -200.0, 400.0, 400.0))
	var c := f.cell_of(0.0, 0.0)
	f.water[f.idx(c.x, c.y)] = 1
	var checks := ProbeStart.checks(MapData.new(), f, null)
	var blocked: Callable = checks["blocked"]
	assert_true(blocked.call(Vector2(1.0, 1.0)), "Wasser")
	assert_false(blocked.call(Vector2(50.0, 50.0)), "Wiese")
	assert_true(blocked.call(Vector2(500.0, 0.0)), "außerhalb der Karte")
