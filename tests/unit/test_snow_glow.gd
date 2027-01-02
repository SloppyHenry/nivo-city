extends "res://tests/test_case.gd"
## A high glow setting must not wash the picture white under snow.


func test_snow_keeps_glow_at_default_strength() -> void:
	var env := Environment.new()
	var look := NightLookConfig.new()
	HazeOptions.snow_closed = 0.0
	HazeOptions.apply_glow(env, 2.0, look)
	var clear := env.glow_intensity
	HazeOptions.snow_closed = 1.0
	HazeOptions.apply_glow(env, 2.0, look)
	assert_true(env.glow_intensity < clear, "weaker under snow")
	assert_true(is_equal_approx(env.glow_intensity, look.glow_intensity), "default strength")
	assert_true(
		is_equal_approx(env.glow_hdr_threshold, HazeOptions.GLOW_THRESHOLD_SNOW), "higher threshold"
	)
	HazeOptions.apply_glow(env, 1.0, look)
	assert_true(is_equal_approx(env.glow_intensity, look.glow_intensity), "default unchanged")
	assert_true(is_equal_approx(env.glow_hdr_threshold, look.glow_threshold), "threshold unchanged")
	HazeOptions.snow_closed = 0.0
