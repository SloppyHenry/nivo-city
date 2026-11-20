extends "res://tests/test_case.gd"
## Tests für die Ausschlussmaske.


func test_point_on_line_blocked() -> void:
	var mask := GreeneryMask.new()
	mask.add_line(PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), 1.0)
	assert_false(mask.is_free(Vector2(5, 0), 0.0))


func test_far_free() -> void:
	var mask := GreeneryMask.new()
	mask.add_line(PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), 1.0)
	assert_true(mask.is_free(Vector2(5, 10), 0.0))


func test_margin() -> void:
	var mask := GreeneryMask.new()
	mask.add_line(PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), 1.0)
	assert_false(mask.is_free(Vector2(5, 1.5), 0.6))
	assert_true(mask.is_free(Vector2(5, 1.5), 0.4))


func test_polygon_blocked() -> void:
	var mask := GreeneryMask.new()
	mask.add_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	)
	assert_false(mask.is_free(Vector2(5, 5), 0.0))


func test_polygon_margin() -> void:
	var mask := GreeneryMask.new()
	mask.add_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	)
	assert_false(mask.is_free(Vector2(11, 5), 2.0))
	assert_true(mask.is_free(Vector2(11, 5), 1.0))
