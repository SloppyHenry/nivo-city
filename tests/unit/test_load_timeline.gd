extends "res://tests/test_case.gd"
## Loading bar by real time instead of fixed step fractions.


func test_default_curve_is_valid() -> void:
	assert_true(LoadTimeline.is_valid(LoadTimeline.DEFAULT))


func test_remap_interpolates_between_points() -> void:
	var t := LoadTimeline.new()
	t.curve = PackedFloat32Array([0.0, 0.0, 0.5, 0.8, 1.0, 1.0])
	assert_almost_eq(t.to_time(0.25), 0.4, 0.001)
	assert_almost_eq(t.to_time(0.75), 0.9, 0.001)
	assert_almost_eq(t.to_time(1.0), 1.0, 0.001)


func test_remap_is_monotone_on_default() -> void:
	var t := LoadTimeline.new()
	var last := 0.0
	for i: int in 101:
		var v := t.to_time(i / 100.0)
		assert_true(v >= last - 0.0001, "Balken läuft nie rückwärts")
		last = v


func test_repeated_value_is_marked_once() -> void:
	var t := LoadTimeline.new()
	t.mark(0.2)
	t.mark(0.65)
	t.mark(0.65)
	t.mark(0.6500001)
	t.mark(1.0)
	var c := t.measured()
	assert_true(LoadTimeline.is_valid(c), "Gemessene Kurve ist gültig")
	assert_eq(c.size(), 8, "0, 0.2, 0.65 und 1.0 je einmal")


func test_invalid_curve_is_rejected() -> void:
	assert_false(LoadTimeline.is_valid(PackedFloat32Array([0.0, 0.0, 0.5, 0.9, 0.4, 1.0])))
