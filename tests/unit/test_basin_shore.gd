extends "res://tests/test_case.gd"
## The open side of a harbour basin reaches the lake: no bar of land at the mouth.


func test_no_dry_strip_at_the_mouth() -> void:
	if not WorksBuild.available():
		return
	var f := WasserbauMap.field(Rect2(-700, -800, 1400, 1600))
	for z: int in range(-40, 1):
		assert_false(is_nan(f.water_height_at(230.0, z)), "dry at z=%d" % z)
