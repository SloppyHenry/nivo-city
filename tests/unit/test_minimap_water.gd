extends "res://tests/test_case.gd"
## Regression test for card 640: minimap water mask must use the active map's HeightField
## instead of leaking the default world_map.json river over elevated land.


func test_elevated_map_hides_world_map_river_on_minimap() -> void:
	WaterQuery.reset()
	var world_data := WorldGround.load_map(WorldGround.MAP)
	assert_false(world_data.is_empty(), "world_map.json loads")
	WaterQuery.use_city(world_data, WorldGround.MIN_RIVER)

	var p1 := Vector2(-1016.2, 506.2)
	var p2 := Vector2(-543.8, -498.8)
	# Without a HeightField (like flat Neontal), the world_map river runs through both points.
	assert_true(WaterQuery.at(p1).wet(), "world_map river covers p1 without terrain")
	assert_true(WaterQuery.at(p2).wet(), "world_map river covers p2 without terrain")

	# With an elevated terrain map (like Rheinwacht mit AKW), both points are dry land
	# while a carved river at x = -160 stays wet.
	var field := HeightField.create(Rect2(Vector2(-1400.0, -700.0), Vector2(1440.0, 1440.0)), 8.0)
	field.heights.fill(18.0)
	for row: int in field.rows:
		for col: int in range(152, 159):
			var idx := row * field.cols + col
			field.heights[idx] = -2.0
			field.water[idx] = 1
	WaterQuery.use_field(field)

	assert_false(WaterQuery.at(p1).wet(), "p1 is dry on elevated terrain")
	assert_false(WaterQuery.at(p2).wet(), "p2 is dry on elevated terrain")
	assert_true(WaterQuery.at(Vector2(-160.0, 0.0)).wet(), "map river stays wet")

	var plan := StreetPlanData.new()
	var road := StreetPlanData.Poly.new()
	road.cls = 0
	road.points = [Vector3(-1200.0, 18.0, -600.0), Vector3(0.0, 18.0, 600.0)]
	plan.roads.append(road)
	var data := CityMapData.of(plan)
	assert_true(data.water != null, "minimap water texture built")
	var img := data.water.get_image()
	for pt: Vector2 in [p1, p2]:
		assert_true(_water_val(data, img, pt) < 0.5, "minimap water texture is dry at %s" % str(pt))
	assert_true(_water_val(data, img, Vector2(-160.0, 0.0)) >= 0.5, "minimap shows real river")
	WaterQuery.reset()


func _water_val(data: CityMapData, img: Image, pt: Vector2) -> float:
	var uv := (pt - data.water_box.position) / data.water_box.size
	var px := clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1)
	var py := clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1)
	return img.get_pixel(px, py).r
