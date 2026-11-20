extends "res://tests/test_case.gd"
## Tests für Poisson-Disk-Stichproben.


func test_min_dist() -> void:
	var poly := PackedVector2Array(
		[Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 100)]
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var pts := PoissonDisk.sample(poly, 5.0, 1000, rng)
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			assert_true(pts[i].distance_to(pts[j]) >= 5.0 - 0.001, "min dist")


func test_inside() -> void:
	var poly := PackedVector2Array(
		[Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 100)]
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pts := PoissonDisk.sample(poly, 5.0, 50, rng)
	for p in pts:
		assert_true(Geometry2D.is_point_in_polygon(p, poly), "inside")


func test_max_count() -> void:
	var poly := PackedVector2Array(
		[Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 100)]
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var pts := PoissonDisk.sample(poly, 5.0, 10, rng)
	assert_true(pts.size() <= 10, "max_count")


func test_deterministic() -> void:
	var poly := PackedVector2Array(
		[Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 100)]
	)
	var r1 := RandomNumberGenerator.new()
	r1.seed = 99
	var a := PoissonDisk.sample(poly, 5.0, 20, r1)
	var r2 := RandomNumberGenerator.new()
	r2.seed = 99
	var b := PoissonDisk.sample(poly, 5.0, 20, r2)
	assert_eq(a.size(), b.size())
	for i in a.size():
		assert_almost_eq(a[i].x, b[i].x, 0.0001)
		assert_almost_eq(a[i].y, b[i].y, 0.0001)


func test_small_poly() -> void:
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(1, 0)])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var pts := PoissonDisk.sample(poly, 1.0, 5, rng)
	assert_eq(pts.size(), 0)


func test_along_line_count() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(100, 0)])
	var pts := PoissonDisk.along_line(line, 10.0, 0.0)
	assert_eq(pts.size(), 11)


func test_along_line_side() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(100, 0)])
	var pts := PoissonDisk.along_line(line, 10.0, 2.0)
	assert_eq(pts.size(), 22)


## Wenige Punkte in großer Fläche: über die ganze Fläche verteilt, nicht geballt.
func test_capped_points_spread_over_area() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var poly := PackedVector2Array(
		[Vector2(0, 0), Vector2(200, 0), Vector2(200, 200), Vector2(0, 200)]
	)
	var pts := PoissonDisk.sample(poly, 4.0, 40, rng)
	assert_eq(pts.size(), 40)
	var box := Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		box = box.expand(p)
	assert_true(box.size.x > 140.0 and box.size.y > 140.0)
