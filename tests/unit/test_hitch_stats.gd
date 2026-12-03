extends "res://tests/test_case.gd"
## Tests für die reine Frame-Statistik HitchStats (T0.1, tools/dev/messung/hitch_stats.gd).

const Stats := preload("res://tools/dev/messung/hitch_stats.gd")


func test_empty_stats_are_zero() -> void:
	var s: RefCounted = Stats.new()
	assert_eq(s.call("count"), 0)
	assert_almost_eq(s.call("avg_usec"), 0.0)
	assert_almost_eq(s.call("percentile_usec", 99.0), 0.0)
	assert_eq(s.call("max_usec"), 0)
	assert_almost_eq(s.call("vsync16_share"), 0.0)


func test_avg_and_max() -> void:
	var s: RefCounted = Stats.new()
	s.call("add", 10000)
	s.call("add", 20000)
	s.call("add", 60000)
	assert_almost_eq(s.call("avg_usec"), 30000.0)
	assert_eq(s.call("max_usec"), 60000)


func test_percentile_nearest_rank() -> void:
	var s: RefCounted = Stats.new()
	for i: int in range(1, 101):
		s.call("add", i * 1000)
	assert_almost_eq(s.call("percentile_usec", 50.0), 50000.0)
	assert_almost_eq(s.call("percentile_usec", 95.0), 95000.0)
	assert_almost_eq(s.call("percentile_usec", 99.0), 99000.0)
	assert_almost_eq(s.call("percentile_usec", 100.0), 100000.0)


func test_over_counts() -> void:
	var s: RefCounted = Stats.new()
	s.call("add", 16667)
	s.call("add", 25001)
	s.call("add", 50001)
	s.call("add", 24000)
	assert_eq(s.call("over_usec", Stats.HITCH_USEC), 2)
	assert_eq(s.call("over_usec", Stats.SPIKE_USEC), 1)


func test_vsync16_share() -> void:
	var s: RefCounted = Stats.new()
	for i: int in range(98):
		s.call("add", 16667)
	s.call("add", 33334)
	s.call("add", 33334)
	assert_almost_eq(s.call("vsync16_share"), 98.0)


func test_times_returns_recording_order() -> void:
	var s: RefCounted = Stats.new()
	s.call("add", 30000)
	s.call("add", 10000)
	var times: Array = s.call("times")
	assert_eq(times, [30000, 10000])
