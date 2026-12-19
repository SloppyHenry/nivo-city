extends "res://tests/test_case.gd"
## Using furniture through the real server ([HomeUseDesk]): sitting with one player per seat,
## switching a lamp (also from the phone), the fridge's snack into the inventory, the radio
## as the room's music, and sleeping through the night alone or only with everyone asleep.

const KEY := "innen/wohnen/einzimmer"


static func _core(players: Array[String]) -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	for i: int in players.size():
		core.handle(GameMessage.hello(1 + i, players[i], players[i].capitalize()))
	core.handle(HomeMessage.fetch(10, "anna", "anna", KEY))
	for p: String in players:
		core.record(p).place = ServerPlace.home_of("anna")
	return core


## Uid of the first starter piece used as [param use].
static func _piece(core: ServerCore, use: String) -> String:
	var stand: Dictionary = core.homes_state["eintraege"]["anna"]
	for m: Dictionary in stand["moebel"]:
		if str(HomeUseDesk.usage().get(str(m["teil"]), "")) == use:
			return str(m["uid"])
	return ""


static func _use(core: ServerCore, who: String, uid: String, station := "") -> Dictionary:
	var out := core.handle(HomeMessage.use_piece(20, who, "anna", uid, station))
	for m: Dictionary in out:
		if (
			str(m["spieler_id"]) == who
			and str(m["typ"]) in [HomeMessage.MOEBEL_GENUTZT, GameMessage.FEHLER]
		):
			return m
	return {}


func test_one_player_per_seat_and_the_phone_only_switches() -> void:
	if not HomeRules.available():
		return
	var core := _core(["anna", "ben"])
	var seat := _piece(core, "sitzen")
	assert_false(seat.is_empty(), "the starter flat has a seat")
	assert_eq(str(_use(core, "anna", seat).get("wirkung", "")), "sitzen")
	assert_eq(str(_use(core, "ben", seat)["typ"]), GameMessage.FEHLER, "taken")
	core.record("ben").place = {}
	assert_eq(str(_use(core, "anna", seat).get("wirkung", "")), "aufstehen")
	var lamp := _piece(core, "lampe")
	core.record("anna").place = {}
	assert_eq(
		str(_use(core, "anna", seat)["typ"]), GameMessage.FEHLER, "sitting needs to be inside"
	)
	if not lamp.is_empty():
		assert_eq(str(_use(core, "anna", lamp).get("wirkung", "")), "an", "lamp from the phone")
		var on: Array = core.homes_state["eintraege"]["anna"]["an"]
		assert_true(lamp in on, "stored as switched on")


func test_fridge_snack_goes_into_the_inventory() -> void:
	if not HomeRules.available():
		return
	var core := _core(["anna"])
	var fridge := _piece(core, "kuehlschrank")
	assert_false(fridge.is_empty(), "the starter flat has a fridge")
	var before := (core.record("anna").leben.get("inventar", []) as Array).size()
	assert_eq(str(_use(core, "anna", fridge).get("wirkung", "")), "snack")
	assert_true((core.record("anna").leben["inventar"] as Array).size() > before, "item added")
	assert_eq(str(_use(core, "anna", fridge)["typ"]), GameMessage.FEHLER, "empty for a while")


func test_sleeping_alone_passes_the_night_but_not_while_others_are_awake() -> void:
	if not HomeRules.available():
		return
	var core := _core(["anna", "ben"])
	var bed := _piece(core, "schlafen")
	assert_false(bed.is_empty(), "the starter flat has a bed")
	core.clock.seconds = 60.0
	var r := _use(core, "anna", bed)
	assert_eq(str(r.get("wirkung", "")), "schlafen")
	assert_true(str(r["text"]).begins_with("Du ruhst dich aus"), "ben is awake")
	assert_eq(core.clock.seconds, 60.0, "no jump")
	core.leave("ben")
	_use(core, "anna", bed)
	r = _use(core, "anna", bed)
	assert_true(str(r["text"]).begins_with("Guten Morgen!"), str(r["text"]))
	assert_true(str(r["text"]).contains("Erholt"), "rest bonus")
	assert_true(core.record("anna").leben.get("erholung") is Dictionary, "stored in life")
	assert_almost_eq(core.clock.hours(), 7.0, 0.01, "morning")
	assert_true((core.homes_state["eintraege"]["anna"]["belegt"] as Dictionary).is_empty(), "up")


func test_a_radio_plays_the_room_station() -> void:
	if not HomeRules.available():
		return
	var core := _core(["anna"])
	var stand: Dictionary = core.homes_state["eintraege"]["anna"]
	stand["moebel"].append(
		{
			"uid": "r1",
			"teil": "plattenspieler_neon",
			"x": 0.0,
			"y": 0.0,
			"z": 0.0,
			"rot": 0,
			"farbe": "standard",
			"wand": "",
			"auf": ""
		}
	)
	assert_eq(MusicDesk.place_of(core.record("anna"), core), "wohnung")
	assert_eq(str(_use(core, "anna", "r1").get("wirkung", "")), "an")
	assert_eq(MusicDesk.place_of(core.record("anna"), core), "radio:nachtschicht")
	_use(core, "anna", "", "blaue_stunde")
	assert_eq(MusicDesk.place_of(core.record("anna"), core), "radio:blaue_stunde")


func test_home_value_goes_along_and_goals_pay() -> void:
	if not HomeRules.available():
		return
	var core := _core(["anna"])
	var anna := core.record("anna")
	anna.wallet.book(9000, "test", 0.0)
	var out := core.handle(HomeMessage.fetch(30, "anna", "anna", KEY))
	var value: Dictionary = out[0]["stand"].get("wohnwert", {})
	assert_true(value.has("gesamt") and value.has("tipps"), "value in the state")
	var cash := anna.wallet.cash
	var fridge := {"art": "setzen", "teil": "kuehlschrank", "x": 0.0, "z": -1.2, "rot": 0}
	out = core.handle(HomeMessage.change(31, "anna", fridge, KEY))
	var state: Dictionary = {}
	for m: Dictionary in out:
		if str(m["typ"]) == HomeMessage.WOHNUNG_STAND and str(m["spieler_id"]) == "anna":
			state = m
	var goals: Array = state.get("ziele", [])
	assert_eq(goals.size(), 1, "first own kitchen: %s" % [state.get("fehler", goals)])
	if goals.size() == 1:
		var price := cash - anna.wallet.cash + int(goals[0]["belohnung"])
		assert_true(price > 0, "bought and got the reward back on top")
