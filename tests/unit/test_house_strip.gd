extends "res://tests/test_case.gd"
## HouseStrip: lot strip on the pointer's side of the nearest street.


func _bands() -> Array[BuildingSnap.Band]:
	var out: Array[BuildingSnap.Band] = []
	out.append(BuildingSnap.Band.new(Vector2(-200, 0), Vector2(200, 0), 8.0))
	return out


func test_strip_on_pointer_side() -> void:
	var s := HouseStrip.at(Vector2(10, 20), _bands())
	assert_true(s != null and s.polygon.size() == 4, "Streifen erwartet")
	for v: Vector2 in s.polygon:
		assert_true(v.y >= 8.0, "Streifen liegt neben der Straße")
	var below := HouseStrip.at(Vector2(10, -20), _bands())
	assert_true(below != null and HouseStrip.center(below).y < 0.0, "andere Straßenseite")


func test_no_strip_far_from_street() -> void:
	assert_true(HouseStrip.at(Vector2(0, 200), _bands()) == null, "zu weit weg")
