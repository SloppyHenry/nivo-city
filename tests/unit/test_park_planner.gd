extends "res://tests/test_case.gd"
## ParkPlanner: lamps and benches along the path, nothing on the path, everything
## in the park, no overlap.


func _rects() -> Dictionary:
	var r := {}
	for key: String in ParkPlanner.models():
		r[key] = Rect2(-0.5, -0.5, 1, 1)
	return r


func _plan() -> Array[GlbPlacement]:
	var park := PackedVector2Array(
		[Vector2(0, 0), Vector2(100, 0), Vector2(100, 80), Vector2(0, 80)]
	)
	var path := PackedVector2Array([Vector2(0, 40), Vector2(100, 40)])
	return ParkPlanner.plan(
		[park] as Array[PackedVector2Array],
		[path] as Array[PackedVector2Array],
		_rects(),
		[] as Array[PackedVector2Array],
		7
	)


func _count(out: Array[GlbPlacement], model: String) -> int:
	var n := 0
	for p: GlbPlacement in out:
		if p.group + "/" + p.model == model:
			n += 1
	return n


func test_lamps_and_benches_along_path() -> void:
	var out := _plan()
	assert_eq(_count(out, ParkPlanner.LAMP), 4, "100 m Weg -> 4 Laternen")
	assert_eq(_count(out, ParkPlanner.BENCH), 2, "Bank jede zweite Laterne")
	var trees := 0
	for key: String in ParkPlanner.TREES:
		trees += _count(out, key)
	assert_true(trees > 15, "Bäume")


func test_inside_park_and_free() -> void:
	var out := _plan()
	# The planner lets 0.001 m² stick out: at a turned corner that is up to 0.045 m.
	var area := Rect2(0, 0, 100, 80).grow(0.05)
	var taken: Array[PackedVector2Array] = []
	for p: GlbPlacement in out:
		for v: Vector2 in p.footprint:
			assert_true(area.has_point(v), "im Park")
			assert_true(absf(v.y - 40.0) > 1.0, "nicht auf dem Weg")
		assert_true(not GlbPlacement.overlaps(p.footprint, taken), "frei")
		taken.append(p.footprint)
