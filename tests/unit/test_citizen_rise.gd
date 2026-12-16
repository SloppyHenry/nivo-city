extends "res://tests/test_case.gd"
## Getting up after a knock-out: the key poses start where the knock-out left the body
## and end standing upright.


func test_each_way_starts_lying_or_sitting_and_ends_standing() -> void:
	for kind: int in CitizenRise.KEYS:
		var keys: Array = CitizenRise.KEYS[kind]
		var first := CitizenRise.sample(keys, 0.0)
		var last := CitizenRise.sample(keys, 1.0)
		if kind == CitizenRise.WALL:
			assert_almost_eq(first[1], 0.14, 0.001)
		else:
			assert_almost_eq(first[1], 1.0, 0.001)
		for j: int in range(1, last.size()):
			assert_almost_eq(last[j], 0.0, 0.001)


func test_blends_smoothly_between_keys() -> void:
	var keys: Array = CitizenRise.KEYS[CitizenRise.KNEES]
	var prev := CitizenRise.sample(keys, 0.0)[1]
	for i: int in range(1, 31):
		var tilt := CitizenRise.sample(keys, i / 100.0)[1]
		assert_true(tilt <= prev + 1e-4)
		assert_true(prev - tilt < 0.15)
		prev = tilt
