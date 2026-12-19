extends "res://tests/test_case.gd"
## Time of day and weather per map (`umgebung`): codec, feature, validation, the day rule of the
## clock and its way through the `uhr` section, and the settings dialog.


func after_each() -> void:
	GameClock.current_day = {}


func _neontal() -> MapData:
	return MapStore.load_map(MapSource.NEONTAL_DIR)


func test_neontal_writes_no_environment_and_same_bytes() -> void:
	var path := MapSource.NEONTAL_DIR.path_join(MapData.FILE)
	var before := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
	var d := MapCodec.to_dict(_neontal())
	assert_false(d.has(MapEnvironment.KEY), "ohne Einstellung kein Schlüssel")
	assert_eq(JSON.stringify(d), JSON.stringify(MapCodec.to_dict(MapCodec.from_dict(before))))


func test_codec_round_trip_and_feature() -> void:
	var m := _neontal()
	m.environment = {"uhrzeit": 2.0, "tempo": 0.0, "wetter": "nebel", "jahreszeit": "herbst"}
	var d := MapCodec.to_dict(m)
	assert_eq(int(d["version"]), MapFeatures.FEATURE_VERSION)
	assert_true(MapFeatures.ENVIRONMENT in (d["braucht"] as Array), "Merkmal umgebung")
	var back := MapCodec.from_dict(JSON.parse_string(JSON.stringify(d)) as Dictionary)
	assert_eq(back.environment["wetter"], "nebel")
	assert_eq(float(back.environment["uhrzeit"]), 2.0)
	assert_eq(float(back.environment["tempo"]), 0.0)
	assert_true(MapValidator.validate(d).is_empty(), "gültig: %s" % [MapValidator.validate(d)])


func test_default_values_write_nothing() -> void:
	var m := _neontal()
	m.environment = MapEnvironment.defaults()
	assert_false(MapCodec.to_dict(m).has(MapEnvironment.KEY))


func test_validator_refuses_day_hours_and_unknown_weather() -> void:
	var d := MapCodec.to_dict(_neontal())
	d[MapEnvironment.KEY] = {"uhrzeit": 12.0, "wetter": "hagel"}
	var err := MapValidator.validate(d)
	assert_eq(err.size(), 2, str(err))
	assert_true(err[0].contains("Nachtstunden"))
	d[MapEnvironment.KEY] = "Mittag"
	assert_eq(MapValidator.validate(d), ["umgebung: kein Wörterbuch"])


func test_older_game_refuses_feature() -> void:
	var probe := {"version": 3.0, "braucht": ["umgebung"]}
	assert_eq(MapFeatures.problem(probe), "", "dieses Spiel kennt umgebung")
	var missing := MapFeatures.missing(["umgebung"], ["profil", "bauart", "gewaesser"])
	assert_eq(missing, ["umgebung"], "ein älteres Spiel nennt das Merkmal")


func test_snow_only_in_winter() -> void:
	var e := MapEnvironment.sanitize({"wetter": "schnee", "jahreszeit": "sommer"})
	assert_eq(e["wetter"], MapEnvironment.AUTO)
	e = MapEnvironment.sanitize({"wetter": "schnee", "jahreszeit": "winter"})
	assert_eq(e["wetter"], "schnee")


func test_day_rule_hours() -> void:
	assert_almost_eq(MapEnvironment.hours(0.0), 21.0, 0.001, "wie bisher 21 Uhr")
	assert_almost_eq(MapEnvironment.hours(120.0), 23.0, 0.001, "eine Stunde je Minute")
	var rule := MapEnvironment.day_rule({"uhrzeit": 3.0, "tempo": 0.0})
	assert_eq(rule, {"start": 3.0, "tempo": 0.0})
	assert_almost_eq(MapEnvironment.hours(5000.0, rule), 3.0, 0.001, "Uhr steht")
	rule = MapEnvironment.day_rule({"uhrzeit": 22.0, "tempo": 2.0})
	assert_almost_eq(SaveGame.clock_hours(60.0, rule), 0.0, 0.001, "doppelt so schnell")
	assert_eq(MapEnvironment.day_rule({}), {}, "Standard schreibt keine Regel")


func test_clock_takes_map_values_and_travels() -> void:
	var clock := GameClock.new()
	clock.start_with({"uhrzeit": 1.0, "tempo": 0.5, "wetter": "regen", "jahreszeit": "herbst"})
	assert_eq(clock.weather["jahreszeit"], "herbst")
	assert_eq((clock.weather["manuell"] as Dictionary)["lage"], "regen")
	assert_almost_eq(clock.hours(), 1.0, 0.001)
	assert_eq(GameClock.current_day, clock.day, "Anzeige ohne Zustand kennt die Regel")
	var section := ServerSections.clock(JSON.parse_string(JSON.stringify(clock.to_dict())))
	assert_eq(section["tag"], {"start": 1.0, "tempo": 0.5})
	var other := GameClock.new()
	other.restore(section)
	assert_eq(other.day, clock.day)
	assert_false(GameClock.new().to_dict().has("tag"), "alte Spielstände bleiben gleich")


func test_server_settings_override_map_weather() -> void:
	var core := ServerCore.new()
	core.clock.start_with({"wetter": "nebel", "jahreszeit": "herbst"})
	WeatherDesk.apply_admin(core, {"wetter": {"jahreszeit": "sommer"}})
	assert_eq(core.clock.weather["jahreszeit"], "sommer", "Verwaltung überschreibt")


func test_dialog_cycles_and_reports() -> void:
	var dlg := MapSettingsDialog.new()
	var got: Array = []
	dlg.applied.connect(func(env: Dictionary, _edge: Dictionary) -> void: got.append(env))
	dlg.values = MapEnvironment.sanitize({})
	dlg.step("uhrzeit", 1)
	assert_eq(float(dlg.values["uhrzeit"]), 22.0)
	dlg.step("uhrzeit", -3)
	assert_eq(float(dlg.values["uhrzeit"]), 5.0, "läuft rundum")
	dlg.step("jahreszeit", -1)  # winter -> herbst
	dlg.values["wetter"] = "schnee"
	dlg.step("jahreszeit", 0)
	assert_eq(dlg.values["wetter"], MapEnvironment.AUTO, "Schnee fällt nur im Winter")
	dlg.call(&"_on_apply")
	assert_eq(got.size(), 1)
	assert_eq(float((got[0] as Dictionary)["uhrzeit"]), 5.0)
	dlg.free()
