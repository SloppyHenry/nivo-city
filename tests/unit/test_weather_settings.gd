extends "res://tests/test_case.gd"
## Weather settings: healthy preset, validation, travel with the clock, native weather.


func test_preset_allows_all_situations() -> void:
	var p := WeatherSettings.preset()
	assert_eq(p["jahreszeit"], "winter")
	assert_eq((p["erlaubt"] as Array).size(), WeatherSettings.SITUATIONS.size())
	assert_almost_eq(float(p["haeufigkeit"]), 1.0)


func test_sanitize_drops_junk() -> void:
	var s := (
		WeatherSettings
		. sanitize(
			{
				"jahreszeit": "monsun",
				"erlaubt": ["regen", "hagel", "regen", 5],
				"haeufigkeit": 99,
				"manuell": {"lage": "tornado", "ab": 1.0},
			}
		)
	)
	assert_eq(s["jahreszeit"], "winter")
	assert_eq(s["erlaubt"], ["regen"])
	assert_almost_eq(float(s["haeufigkeit"]), WeatherSettings.MAX_FREQUENCY)
	assert_false(s.has("manuell"))


func test_manual_until_revoked() -> void:
	var s := WeatherSettings.sanitize({"manuell": {"lage": "gewitter", "ab": 30}})
	assert_eq(s["manuell"], {"lage": "gewitter", "ab": 30.0, "bis": -1.0})


func test_weather_travels_with_the_clock() -> void:
	var clock := GameClock.new()
	clock.weather = WeatherSettings.sanitize({"jahreszeit": "sommer"})
	var back := GameClock.new()
	back.restore(clock.to_dict())
	assert_eq(back.weather["jahreszeit"], "sommer")
	var sections := ServerSections.sanitize({"uhr": clock.to_dict()})
	assert_eq(sections["uhr"]["wetter"]["jahreszeit"], "sommer")


func test_old_save_without_weather_gets_preset() -> void:
	var clock := GameClock.new()
	clock.restore({"sekunden": 5.0})
	assert_eq(clock.weather, WeatherSettings.preset())


func test_native_manual_thunderstorm() -> void:
	if not ClassDB.class_exists(WeatherSettings.NATIVE):
		return
	var s := WeatherSettings.sanitize({"manuell": {"lage": "gewitter", "ab": 0}})
	var w := WeatherSettings.sample(600.0, s)
	assert_eq(w["lage"], "gewitter")
	assert_true(float(w["blitze"]) > 0.9)
	assert_true(float(w["naesse"]) > 0.5)
