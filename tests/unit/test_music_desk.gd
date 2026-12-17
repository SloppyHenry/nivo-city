extends "res://tests/test_case.gd"
## Music desk: changes from PC or phone, the state in `zustand`, the clock for the next track.

const ID := GameMessage.LOCAL_PLAYER

var _now: int = 1_800_000_000


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return _now
	core.handle(GameMessage.hello(1, ID))
	return core


func _first_station() -> String:
	return str((MusicRules.catalog()["sender"] as Array)[0]["id"])


func test_state_carries_the_radio() -> void:
	if not MusicRules.available():
		return
	var state := _core().state_of(ID)
	var music: Dictionary = state["musik"]
	assert_eq(music["modus"], "radio")
	assert_true(str(music["url"]).begins_with("https://"), "track to fetch")
	assert_true(int(music["rest_ms"]) > 0)


func test_change_reaches_every_device_and_is_saved() -> void:
	if not MusicRules.available():
		return
	var core := _core()
	var change := {"aktion": "sender", "sender": _first_station(), "modus": "liste"}
	var out := core.handle(MusicMessage.change(2, ID, change))
	assert_eq(out.size(), 1)
	assert_eq(out[0]["typ"], MusicMessage.MUSIK_STAND)
	assert_eq(out[0]["musik"]["modus"], "liste")
	assert_eq(core.record(ID).to_dict(true)["musik"]["modus"], "liste")
	out = core.handle(MusicMessage.change(3, ID, {"aktion": "lautstaerke", "wert": 400}))
	assert_eq(out[0]["typ"], GameMessage.FEHLER)


func test_clock_starts_the_next_track() -> void:
	if not MusicRules.available():
		return
	var core := _core()
	# Started on the phone: headphones on, so it is heard on foot.
	var change := {
		"aktion": "sender", "sender": _first_station(), "modus": "liste", "vom_handy": true
	}
	var first := str(core.handle(MusicMessage.change(2, ID, change))[0]["musik"]["titel"])
	var player := core.record(ID)
	var clock := MusicClock.new()
	assert_eq(clock.tick(core, 1.0), [] as Array[Dictionary], "nothing due yet")
	_now = player.music_due_ms / 1000 + 1
	var out := clock.tick(core, 1.0)
	assert_eq(out.size(), 1)
	assert_true(str(out[0]["musik"]["titel"]) != first, "next track")


func test_catalog_only_for_the_asker() -> void:
	if not MusicRules.available():
		return
	var core := _core()
	var out := core.handle(
		{"typ": MusicMessage.MUSIK_KATALOG_HOLEN, "anfrage_id": 4, "spieler_id": ID}
	)
	assert_eq(out[0]["typ"], MusicMessage.MUSIK_KATALOG)
	assert_true((out[0]["katalog"]["titel"] as Array).size() > 0)


func test_on_foot_only_with_headphones() -> void:
	if not MusicRules.available():
		return
	var core := _core()
	var out := core.handle(MusicMessage.change(2, ID, {"aktion": "spielen"}))
	assert_false(bool(out[0]["musik"]["hoerbar"]), "no car, no headphones: silent")
	out = core.handle(MusicMessage.change(3, ID, {"aktion": "spielen", "vom_handy": true}))
	assert_true(bool(out[0]["musik"]["kopfhoerer"]))
	assert_true(bool(out[0]["musik"]["hoerbar"]))
