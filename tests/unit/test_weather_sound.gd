extends "res://tests/test_case.gd"
## Weather sound levels and the sounds' files.


func test_level_is_silent_without_weather() -> void:
	assert_eq(WeatherSound.level(0.0, -10.0), WeatherSound.SILENT_DB)


func test_level_reaches_full_at_one() -> void:
	assert_almost_eq(WeatherSound.level(1.0, -10.0), -10.0, 0.01)
	assert_true(WeatherSound.level(0.5, -10.0) < -10.0)


func test_sound_files_load() -> void:
	for path: String in [SoundPaths.RAIN, SoundPaths.WIND, SoundPaths.THUNDER]:
		assert_true(load(path) is AudioStreamWAV, path)
