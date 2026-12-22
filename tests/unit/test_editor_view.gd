extends "res://tests/test_case.gd"
## Editor camera (zoom curve, limits) and the calm editor weather.


func test_pitch_gets_steeper_with_height() -> void:
	var cam := EditorCamera.new()
	var low := cam.pitch_at(EditorCamera.MIN_HEIGHT)
	var mid := cam.pitch_at(400.0)
	var high := cam.pitch_at(cam.max_height)
	assert_almost_eq(low, EditorCamera.PITCH_LOW, 0.01)
	assert_almost_eq(high, EditorCamera.PITCH_HIGH, 0.01)
	assert_true(mid < low and mid > high, "%f %f %f" % [low, mid, high])
	cam.free()


func test_target_stays_over_the_map() -> void:
	var cam := BuildCamera.new()
	var map := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 0, "Rand")
	cam.fit_map(map)
	cam.jump_to(Vector2(99999.0, -99999.0), 300.0)
	var edge := map.bounds.end.x + EditorCamera.BOUNDS_MARGIN
	assert_almost_eq(cam.target.x, edge, 0.01)
	assert_almost_eq(cam.target.y, map.bounds.position.y - EditorCamera.BOUNDS_MARGIN, 0.01)
	cam.free()


func test_zoom_range_follows_map_size() -> void:
	var cam := BuildCamera.new()
	cam.fit_map(MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 0, "Klein"))
	var small := cam.max_height
	cam.fit_map(MapTemplates.create(MapTemplates.KIND_EMPTY, 3, 0, "Groß"))
	assert_true(cam.max_height > small)
	cam.jump_to(Vector2.ZERO, 99999.0)
	assert_almost_eq(cam.height, cam.max_height, 0.01)
	cam.zoom_by(-99999.0)
	assert_almost_eq(cam.height, EditorCamera.MIN_HEIGHT, 0.01)
	cam.free()


func test_calm_weather_is_clear_and_dry_at_once() -> void:
	var view := WeatherView.new()
	view.set_calm(true)
	assert_eq(view.now["lage"], "klar")
	assert_eq(float(view.now["schnee"]), 0.0)
	assert_eq(float(view.now["schneedecke"]), 0.0)
	assert_eq(float(view.now["regen"]), 0.0)
	view.free()
