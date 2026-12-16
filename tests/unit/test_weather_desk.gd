extends "res://tests/test_case.gd"
## Weather desk: only the host changes the weather, manual orders, admin orders.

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
