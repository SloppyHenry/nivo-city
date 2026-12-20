extends "res://tests/test_case.gd"
## Parked cars keep off lamps, trees and benches ([ParkedSpotFilter]).


func test_a_post_in_the_footprint_blocks_the_spot() -> void:
	var g := ParkedSpotFilter.grid(PackedVector2Array([Vector2(10.0, 1.0)]))
	assert_false(ParkedSpotFilter.is_clear(g, Vector3(10.0, 0.0, 0.0), 0.0), "beside the car")
	assert_false(ParkedSpotFilter.is_clear(g, Vector3(10.0, 0.0, 0.0), PI / 2.0), "turned")


func test_a_post_further_away_leaves_it_free() -> void:
	var g := ParkedSpotFilter.grid(PackedVector2Array([Vector2(10.0, 1.0)]))
	assert_true(ParkedSpotFilter.is_clear(g, Vector3(20.0, 0.0, 0.0), 0.0))
	assert_true(ParkedSpotFilter.is_clear(g, Vector3(10.0, 0.0, 4.0), PI / 2.0), "past its end")
