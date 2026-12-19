extends "res://tests/test_case.gd"
## Tests rund um weather (zusammengelegt aus 3 Dateien).

# --- weather_desk --------------------------------------------------
# Weather desk: only the host changes the weather, manual orders, admin orders.

const ID := GameMessage.LOCAL_PLAYER


func _core(player: String = ID) -> ServerCore:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, player))
	return core


func test_host_changes_weather_and_everyone_gets_state() -> void:
	var core := _core()
	var out := core.handle(
		WeatherMessage.change(2, ID, {"jahreszeit": "sommer", "erlaubt": ["klar"]})
	)
	assert_eq(core.clock.weather["jahreszeit"], "sommer")
	assert_eq(core.clock.weather["erlaubt"], ["klar"])
	assert_eq(out.size(), 1)
	assert_eq(out[0]["typ"], GameMessage.ZUSTAND)
	assert_eq(out[0]["zustand"]["uhr"]["wetter"]["jahreszeit"], "sommer")


func test_guest_may_not_change_weather() -> void:
	var core := _core("gast")
	var out := core.handle(WeatherMessage.change(2, "gast", {"jahreszeit": "sommer"}))
	assert_eq(out[0]["typ"], GameMessage.FEHLER)
	assert_eq(core.clock.weather["jahreszeit"], "winter")


func test_manual_for_hours_and_end() -> void:
	var core := _core()
	core.clock.seconds = 100.0
	core.handle(WeatherMessage.change(2, ID, {}, {"lage": "gewitter", "stunden": 3.0}))
	assert_eq(core.clock.weather["manuell"], {"lage": "gewitter", "ab": 100.0, "bis": 280.0})
	core.handle(WeatherMessage.change(3, ID, {}))
	assert_true(core.clock.weather.has("manuell"), "kept without a manual part")
	core.handle(WeatherMessage.change(4, ID, {}, {"lage": "", "stunden": 0.0}))
	assert_false(core.clock.weather.has("manuell"))


func test_seed_survives_changes() -> void:
	var core := _core()
	core.clock.weather["seed"] = 77
	core.handle(WeatherMessage.change(2, ID, {"jahreszeit": "herbst"}))
	assert_eq(core.clock.weather["seed"], 77)


func test_admin_order_applies_once_per_number() -> void:
	var core := _core()
	var values := {
		"wetter": {"jahreszeit": "winter"},
		"wetter_manuell": {"lage": "schnee", "stunden": 0.0, "nr": 9001 + randi() % 1000},
	}
	core.clock.seconds = 50.0
	WeatherDesk.apply_admin(core, values)
	assert_eq(core.clock.weather["manuell"]["ab"], 50.0)
	core.clock.seconds = 90.0
	WeatherDesk.apply_admin(core, values)
	assert_eq(core.clock.weather["manuell"]["ab"], 50.0, "same order not restarted")


func test_admin_order_zero_keeps_host_choice() -> void:
	var core := _core()
	core.handle(WeatherMessage.change(2, ID, {}, {"lage": "nebel", "stunden": 0.0}))
	WeatherDesk.apply_admin(core, {"wetter": {}, "wetter_manuell": {"lage": "", "nr": 0}})
	assert_eq(core.clock.weather["manuell"]["lage"], "nebel")


# --- weather_settings ----------------------------------------------
# Weather settings: healthy preset, validation, travel with the clock, native weather.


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


# --- weather_sound -------------------------------------------------
# Weather sound levels and the sounds' files.


func test_level_is_silent_without_weather() -> void:
	assert_eq(WeatherSound.level(0.0, -10.0), WeatherSound.SILENT_DB)


func test_level_reaches_full_at_one() -> void:
	assert_almost_eq(WeatherSound.level(1.0, -10.0), -10.0, 0.01)
	assert_true(WeatherSound.level(0.5, -10.0) < -10.0)


func test_sound_files_load() -> void:
	for path: String in [SoundPaths.RAIN, SoundPaths.WIND, SoundPaths.THUNDER]:
		assert_true(load(path) is AudioStreamWAV, path)
