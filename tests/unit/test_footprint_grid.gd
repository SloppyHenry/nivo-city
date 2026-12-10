extends "res://tests/test_case.gd"
## FootprintGrid must report the same as GlbPlacement.overlaps over the whole list.


func _square(c: Vector2, half: float) -> PackedVector2Array:
	return PackedVector2Array(
		[
			c + Vector2(-half, -half),
			c + Vector2(half, -half),
			c + Vector2(half, half),
			c + Vector2(-half, half)
		]
	)


func test_same_answer_as_linear_check() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var list: Array[PackedVector2Array] = []
	var grid := FootprintGrid.new()
	for i: int in 300:
		var p := _square(
			Vector2(rng.randf_range(-400, 400), rng.randf_range(-400, 400)), rng.randf_range(2, 40)
		)
		list.append(p)
		grid.add(p)
	var differ := 0
	for i: int in 500:
		var q := _square(
			Vector2(rng.randf_range(-450, 450), rng.randf_range(-450, 450)), rng.randf_range(1, 60)
		)
		if grid.overlaps(q) != GlbPlacement.overlaps(q, list):
			differ += 1
	assert_eq(differ, 0, "Raster und lineare Prüfung stimmen überein")


func test_cell_shared_by_many() -> void:
	var grid := FootprintGrid.new()
	for i: int in 5:
		grid.add(_square(Vector2(i * 3.0, 0), 1.0))
	assert_true(
		grid.overlaps(_square(Vector2(12, 0), 0.8)), "letztes Polygon derselben Zelle gefunden"
	)
	assert_false(grid.overlaps(_square(Vector2(1.5, 5), 0.4)), "freie Stelle bleibt frei")
	assert_eq(grid.size(), 5)


func test_empty_footprint_is_ignored() -> void:
	var grid := FootprintGrid.new()
	grid.add(PackedVector2Array())
	assert_eq(grid.size(), 0)
	assert_false(grid.overlaps(_square(Vector2.ZERO, 1.0)))


func test_push_out_of_rotated_building() -> void:
	var grid := FootprintGrid.new()
	var diamond := PackedVector2Array(
		[Vector2(0, -10), Vector2(10, 0), Vector2(0, 10), Vector2(-10, 0)]
	)
	grid.add(diamond)
	# Corner of the bounding rectangle: outside the rotated house, so free.
	assert_eq(grid.push_out(Vector2(8, 8), 1.0), Vector2(8, 8), "Ecke des Hüllrechtecks frei")
	var out := grid.push_out(Vector2(1, 1), 1.0)
	assert_false(Geometry2D.is_point_in_polygon(out, diamond), "aus dem Haus geschoben")
	assert_almost_eq(out.length(), 10.0 / sqrt(2.0) + 1.0, 0.01, "1 m vor der Wand")


func test_blocks_only_below_top() -> void:
	var g := FootprintGrid.new()
	g.add(
		PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)]), 30.0
	)
	assert_true(g.blocks(Vector3(5, 10, 5)), "im Haus")
	assert_false(g.blocks(Vector3(5, 35, 5)), "über dem Dach")
	assert_false(g.blocks(Vector3(15, 10, 5)), "daneben")


func test_camera_stops_before_wall() -> void:
	var g := FootprintGrid.new()
	g.add(
		PackedVector2Array([Vector2(-5, 20), Vector2(5, 20), Vector2(5, 30), Vector2(-5, 30)]), 50.0
	)
	var d := DebugCamera.free_distance(g, Vector3(0, 2, 0), 0.0, 0.1, 80.0)
	assert_true(d < 20.0 and d > 15.0, "vor der Wand: %f" % d)
	assert_eq(DebugCamera.free_distance(g, Vector3(0, 2, 0), PI, 0.1, 80.0), 80.0, "freie Seite")


func test_camera_lifts_over_building() -> void:
	var g := FootprintGrid.new()
	g.add(
		PackedVector2Array([Vector2(-5, 20), Vector2(5, 20), Vector2(5, 30), Vector2(-5, 30)]), 30.0
	)
	var p := DebugCamera.free_pitch(g, Vector3(0, 2, 0), 0.0, 0.1, 80.0)
	assert_true(p > 0.1 and p < DebugCamera.MAX_PITCH, "über das Dach: %f" % p)
	assert_eq(DebugCamera.free_distance(g, Vector3(0, 2, 0), 0.0, p, 80.0), 80.0, "Blick frei")
	assert_eq(DebugCamera.free_pitch(g, Vector3(0, 2, 0), PI, 0.1, 80.0), 0.1, "freie Seite")
