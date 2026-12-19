extends "res://tests/test_case.gd"
## Tests rund um hitch (zusammengelegt aus 2 Dateien).

# --- hitch_routes --------------------------------------------------
# Tests for the routes of the hitch driver (tools/dev/messung/hitch_routes.gd):
# every route has a duration and keeps its pose within the camera limits.

const Routes := preload("res://tools/dev/messung/hitch_routes.gd")


func test_all_five_routes_have_positive_seconds() -> void:
	var names: Array = Routes.route_names()
	assert_eq(names.size(), 5, "Fünf Routen erwartet.")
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


func test_unknown_route_falls_back_to_still() -> void:
	var pose: Array = Routes.pose("rand_flug", 1.0, 30.0)
	assert_eq(pose, Routes.pose("still", 0.0, 30.0), "Unbekannte Route landet auf still.")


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


# --- hitch_stats ---------------------------------------------------
# Tests for the pure frame statistics HitchStats (tools/dev/messung/hitch_stats.gd).

const Stats := preload("res://tools/dev/messung/hitch_stats.gd")


func test_empty_stats_are_zero() -> void:
	var s: RefCounted = Stats.new()
	assert_eq(s.call("count"), 0)
	assert_almost_eq(s.call("avg_usec"), 0.0)
	assert_almost_eq(s.call("percentile_usec", 99.0), 0.0)
	assert_eq(s.call("max_usec"), 0)
	assert_almost_eq(s.call("vsync16_share"), 0.0)


func test_avg_and_max() -> void:
	var s: RefCounted = Stats.new()
	s.call("add", 10000)
	s.call("add", 20000)
	s.call("add", 60000)
	assert_almost_eq(s.call("avg_usec"), 30000.0)
	assert_eq(s.call("max_usec"), 60000)


func test_percentile_nearest_rank() -> void:
	var s: RefCounted = Stats.new()
	for i: int in range(1, 101):
		s.call("add", i * 1000)
	assert_almost_eq(s.call("percentile_usec", 50.0), 50000.0)
	assert_almost_eq(s.call("percentile_usec", 95.0), 95000.0)
	assert_almost_eq(s.call("percentile_usec", 99.0), 99000.0)
	assert_almost_eq(s.call("percentile_usec", 100.0), 100000.0)


func test_over_counts() -> void:
	var s: RefCounted = Stats.new()
	s.call("add", 16667)
	s.call("add", 25001)
	s.call("add", 50001)
	s.call("add", 24000)
	assert_eq(s.call("over_usec", Stats.HITCH_USEC), 2)
	assert_eq(s.call("over_usec", Stats.SPIKE_USEC), 1)


func test_vsync16_share() -> void:
	var s: RefCounted = Stats.new()
	for i: int in range(98):
		s.call("add", 16667)
	s.call("add", 33334)
	s.call("add", 33334)
	assert_almost_eq(s.call("vsync16_share"), 98.0)


func test_times_returns_recording_order() -> void:
	var s: RefCounted = Stats.new()
	s.call("add", 30000)
	s.call("add", 10000)
	var times: Array = s.call("times")
	assert_eq(times, [30000, 10000])
