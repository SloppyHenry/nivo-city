extends "res://tests/test_case.gd"
## Tests für die Routen des Hitch-Treibers (T0.2, tools/dev/hitch_routes.gd):
## jede Route hat eine Dauer und bleibt mit ihrer Pose in den Kamera-Grenzen.

const Routes := preload("res://tools/dev/hitch_routes.gd")


func test_all_six_routes_have_positive_seconds() -> void:
	var names: Array = Routes.route_names()
	assert_eq(names.size(), 6, "Sechs Routen erwartet.")
	for route: String in names:
		assert_true(Routes.seconds(route) > 0.0, "Dauer positiv: " + route)


func test_pose_stays_in_camera_bounds() -> void:
	for route: String in Routes.route_names():
		if Routes.is_auto(route):
			continue
		var dur: float = Routes.seconds(route)
		for t: float in [0.0, dur * 0.5, dur]:
			var pose: Array = Routes.pose(route, t, dur)
			assert_eq(pose.size(), 4, "Pose hat 4 Elemente: " + route)
			var target: Vector3 = pose[0]
			var distance: float = pose[3]
			assert_true(target.is_finite(), "Target endlich: " + route)
			assert_true(distance >= 6.0 and distance <= 380.0, "Distanz im Limit: " + route)
			var pitch: float = pose[2]
			assert_true(pitch >= 0.094 and pitch <= 1.45, "Pitch im Limit: " + route)


func test_strasse_flug_crosses_core_and_suburb() -> void:
	var dur: float = Routes.seconds("strasse_flug")
	var start: Array = Routes.pose("strasse_flug", 0.0, dur)
	var end: Array = Routes.pose("strasse_flug", dur, dur)
	assert_true(start[0].x <= -380.0 + 1.0, "Start westlich des Kerns.")
	assert_true(end[0].x >= 380.0 - 1.0, "Ende östlich in der Vorort.")
	assert_almost_eq(start[1], end[1], 0.0001, "Yaw konstant.")


func test_rand_flug_goes_out_and_back() -> void:
	var dur: float = Routes.seconds("rand_flug")
	var mid: Array = Routes.pose("rand_flug", dur * 0.5, dur)
	var start: Array = Routes.pose("rand_flug", 0.0, dur)
	var end: Array = Routes.pose("rand_flug", dur, dur)
	assert_true(mid[0].x >= 2400.0 - 1.0, "Mitte am fernsten Punkt.")
	assert_true(start[0].x <= 400.0 + 1.0 and end[0].x <= 400.0 + 1.0, "Zurück am Rand.")


func test_zoom_reaches_max_in_the_middle() -> void:
	var dur: float = Routes.seconds("zoom")
	var mid: Array = Routes.pose("zoom", dur * 0.5, dur)
	var edge: Array = Routes.pose("zoom", 0.0, dur)
	assert_true(mid[3] >= 379.0, "Mitte auf maximaler Distanz.")
	assert_true(edge[3] <= 31.0, "Start auf minimaler Distanz.")


func test_auto_route_has_waypoints() -> void:
	assert_true(Routes.is_auto("auto"))
	assert_false(Routes.is_auto("still"))
	assert_true(Routes.AUTO_WAYPOINTS.size() >= 3, "Genug Wegpunkte für eine Runde.")
	assert_true(is_finite(Routes.auto_start_heading()), "Startrichtung endlich.")
