extends "res://tests/test_case.gd"
## Houses keep their full model long enough ([NearDetail]).


func test_houses_stay_detailed_close_by() -> void:
	var house := NearDetail.least(Vector3(12.0, 14.0, 10.0), 540.0)
	assert_eq(house, NearDetail.HOUSE)
	assert_eq(NearDetail.least(Vector3.ONE, 540.0), NearDetail.SMALL)
	assert_true(NearDetail.least(Vector3(12.0, 14.0, 10.0), 360.0) < house, "coarse picture")
	assert_true(NearDetail.least(Vector3(12.0, 14.0, 10.0), 1080.0) > house, "fine picture")


func test_a_model_may_ask_for_more() -> void:
	assert_eq(NearDetail.until("altstadt/haus_hoch", 400.0), 400.0)
	assert_true(NearDetail.until("altstadt/haus_hoch", 35.0) >= 60.0, "not at 35 m any more")
