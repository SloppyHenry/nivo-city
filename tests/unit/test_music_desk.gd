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


## The player hears nothing for a while (on foot), then gets into a car: the state must show
## the track running now, with time left, and the clock must keep starting the next ones.
func test_getting_in_after_a_silent_while_joins_the_running_track() -> void:
	if not MusicRules.available():
		return
	var core := _core()
	var player := core.record(ID)
	MusicDesk.stand(core, player)
	assert_eq(player.music_due_ms, 0, "on foot nothing is heard, so nothing is due")
	_now += 1200
	player.mode = PlayerModeSwitch.Mode.AUTO
	var out := MusicDesk.moved(core, player)
	assert_eq(out.size(), 1)
	var music: Dictionary = out[0]["musik"]
	assert_true(int(music["rest_ms"]) > 0, "the track has time left: %s" % music["rest_ms"])
	assert_true(
		int(music["position_ms"]) < int(music["laeuft"]["dauer_ms"]), "position within the track"
	)
	var clock := MusicClock.new()
	for i in 4:
		assert_true(player.music_due_ms > 0, "track change %d is scheduled" % (i + 1))
		var before := str(player.musik["titel"])
		_now = player.music_due_ms / 1000 + 1
		assert_eq(clock.tick(core, 1.0).size(), 1, "track change %d" % (i + 1))
		assert_true(str(player.musik["titel"]) != before, "another track")


## Others see the headphones while music runs on foot, also from the phone, not in the car.
func test_others_see_the_headphones_only_on_foot() -> void:
	if not MusicRules.available():
		return
	var core := _core()
	core.handle(GameMessage.hello(9, "ben", "Ben"))
	core.profiles.take()
	var worn := func() -> Array:
		return core.profiles.take().map(
			func(m: Dictionary) -> int: return int(m["avatar"].get("kopfhoerer", 0))
		)
	var player := core.record(ID)
	player.mode = PlayerModeSwitch.Mode.FUSS
	var to_phone := {"aktion": "ausgabe", "ausgabe": "handy", "vom_handy": true}
	core.handle(MusicMessage.change(2, ID, to_phone))
	assert_eq(worn.call(), [1], "music on the phone")
	player.mode = PlayerModeSwitch.Mode.AUTO
	MusicDesk.moved(core, player)
	assert_eq(worn.call(), [0], "the car has loudspeakers")
	player.mode = PlayerModeSwitch.Mode.FUSS
	MusicDesk.moved(core, player)
	assert_eq(worn.call(), [1], "on foot again")
	core.handle(MusicMessage.change(3, ID, {"aktion": "pause"}))
	assert_eq(worn.call(), [0], "music off")


## The link drops messages with unknown fields: every answer has to pass its check, or the PC
## never learns about the new station.
func test_every_answer_passes_the_link() -> void:
	if not MusicRules.available():
		return
	var core := _core()
	var wishes: Array[Dictionary] = [
		{"aktion": "sender", "sender": _first_station(), "modus": "radio"},
		{"aktion": "pause", "vom_handy": true},
		{"aktion": "spielen", "vom_handy": true},
	]
	for wish: Dictionary in wishes:
		for reply: Dictionary in core.handle(MusicMessage.change(2, ID, wish)):
			assert_eq(GameMessage.problem(reply), "", str(wish["aktion"]))
	for reply: Dictionary in core.handle(
		{"typ": MusicMessage.MUSIK_KATALOG_HOLEN, "anfrage_id": 4, "spieler_id": ID}
	):
		assert_eq(GameMessage.problem(reply), "", "catalog")
