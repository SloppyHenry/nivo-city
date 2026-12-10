extends "res://tests/test_case.gd"
## Drive test route: the start piece of an AI car also comes from the Rust sim
## (it crashed on [NativeDriver], which has no lane piece).


func test_route_starts_at_the_car() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var city := TestSimTrace.build_city(root, [0.0])
	var traffic := city.life.vehicles
	assert_true(traffic.vehicles.size() > 0, "KI-Autos vorhanden")
	var route := DriveRoute.plan(city.life, 0, 300.0)
	assert_true(route.size() > 10, "Wegpunkte: %d" % route.size())
	var at := traffic.vehicles[0].driver.position()
	var piece: Array = traffic.lane_state(0)
	var pts: PackedVector3Array = city.life.lanes.pieces[int(piece[0])].points
	assert_true(route[0].is_equal_approx(Vector2(pts[0].x, pts[0].z)), "Start am Teilstück")
	assert_true(route[0].distance_to(at) <= city.life.lanes.pieces[int(piece[0])].length + 1.0)
	MapSource.reset()
	city.free()
