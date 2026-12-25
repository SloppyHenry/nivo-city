extends "res://tests/test_case.gd"
## Furnishing a bought apartment through the real server: the game's model with its plan
## size is taken over, pieces may not stand in inner walls, and the home stays separate.

const ADDRESS := "altstadt/haus_a@10,20#2.1"


static func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	var anna := core.record("anna")
	anna.wallet.book(20000, "test", 0.0)
	anna.leben["eigentum"] = [
		{
			"adresse": ADDRESS,
			"stand": "leer",
			"preis": 1,
			"seit": 0,
			"mieter": "",
			"miete": 0,
			"abgerechnet": 0,
			"bis": 0,
			"runde": 0
		}
	]
	return core


func test_bought_flat_takes_the_game_plan_and_its_walls() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var typ := FlatHome.model_of(ADDRESS, Vector2(9.0, 9.0))
	var fetch := HomeMessage.fetch(2, "anna", "anna", typ)
	fetch["adresse"] = ADDRESS
	var out := core.handle(fetch)
	assert_eq(str(out[0]["typ"]), HomeMessage.WOHNUNG_STAND, str(out[0].get("text", "")))
	assert_eq(str(out[0]["adresse"]), ADDRESS)
	assert_eq(str(out[0]["stand"]["typ"]), typ, "the game's size is stored")
	assert_eq((out[0]["stand"]["moebel"] as Array).size(), 0, "a bought flat starts empty")
	var ok := false
	var id := 3
	for gx: float in [-2.0, -1.0, 0.0, 1.0, 2.0]:
		for gz: float in [1.0, 2.0, 3.0]:
			if ok:
				break
			var free := {"art": "setzen", "teil": "stuhl_holz", "x": gx, "z": gz, "rot": 0}
			id += 1
			var change := HomeMessage.change(id, "anna", free, typ)
			change["adresse"] = ADDRESS
			for m: Dictionary in core.handle(change):
				ok = (
					ok
					or (
						str(m["typ"]) == HomeMessage.WOHNUNG_STAND
						and m["stand"]["moebel"].size() == 1
					)
				)
	assert_true(ok, "placed somewhere free in the flat")
	var home: Dictionary = (core.homes_state["eintraege"] as Dictionary).get("anna", {})
	assert_true(home.is_empty() or (home["moebel"] as Array).size() != 1, "the home is apart")


const HOUSE := "altstadt/haus_fachwerk@10,20#0.3"


## A save from before the house had rooms of its own: every piece goes into the storage, once.
func test_new_rooms_send_the_furniture_into_the_storage_once() -> void:
	if not HomeRules.available():
		return
	var pieces := []
	for i: int in 5:
		pieces.append({"uid": "m%d" % i, "teil": "stuhl_holz", "x": i * 0.7, "y": 0.05, "z": 1.0})
	var old := {"typ": "wohnung:%s~8.0x12.0" % HOUSE, "masse": 2, "rev": 3, "moebel": pieces}
	var saved := {"eintraege": {"anna|" + HOUSE: old}, "lager": {}}
	assert_eq(HomeRules.rebuild_to(saved), 3, "the file from before is kept")
	var core := _core()
	core.record("anna").leben["eigentum"][0]["adresse"] = HOUSE
	core.homes_state = HomeRules.sanitize(saved)
	assert_eq(_stored(core), 5, "all pieces are in the storage")
	assert_eq(HomeRules.sanitize(core.homes_state), core.homes_state, "a second load does nothing")
	assert_eq(HomeRules.rebuild_to(core.homes_state), 0)
	var visits: Array[Dictionary] = []
	for id: int in [2, 3]:
		var fetch := HomeMessage.fetch(id, "anna", "anna")
		fetch["adresse"] = HOUSE + ("+1" if id == 2 else "")
		var out := core.handle(fetch)
		assert_eq(GameMessage.problem(out[0]), "", "a valid message")
		visits.append(out[0])
	assert_eq(int(visits[0]["neue_raeume"]["moebel"]), 5, "the owner is told")
	assert_false(visits[1].has("neue_raeume"), "but only once")
	assert_eq(_stored(core), 5)
	assert_true(HouseHome.news({"moebel": 5}, "de").contains("Möbellager"))
	assert_true(HouseHome.news({"moebel": 5}, "en").contains("storage"))


## The server moves a whole house into a storage that is full already, and keeps it there.
func test_a_full_storage_takes_the_furniture_on_the_server() -> void:
	if not HomeRules.available():
		return
	var pieces := []
	for i: int in 5:
		pieces.append({"uid": "m%d" % i, "teil": "stuhl_holz", "x": i * 0.7, "y": 0.05, "z": 1.0})
	var old := {"typ": "wohnung:%s~8.0x12.0" % HOUSE, "masse": 2, "rev": 3, "moebel": pieces}
	var full := [{"teil": "stuhl_holz", "farbe": "standard", "anzahl": 99}]
	for i: int in range(1, 300):
		full.append({"teil": "stuhl_billig", "farbe": "#%06x" % i, "anzahl": 1})
	var core := _core()
	core.record("anna").leben["eigentum"][0]["adresse"] = HOUSE
	core.homes_state = HomeRules.sanitize(
		{"eintraege": {"anna|" + HOUSE: old}, "lager": {"anna": full}}
	)
	var cash := core.record("anna").wallet.cash
	for id: int in [2, 3]:
		var fetch := HomeMessage.fetch(id, "anna", "anna")
		fetch["adresse"] = HOUSE
		core.handle(fetch)
		assert_eq(_stored(core), 99 + 299 + 5, "every piece is in the storage")
		core.homes_state = HomeRules.sanitize(JSON.parse_string(JSON.stringify(core.homes_state)))
	assert_eq(core.record("anna").wallet.cash, cash, "no money instead of furniture")


static func _stored(core: ServerCore) -> int:
	var sum := 0
	for d: Dictionary in (core.homes_state.get("lager", {}) as Dictionary).get("anna", []):
		sum += int(d["anzahl"])
	return sum


## Every storey is a furnishing of its own; the furniture and walls of the house are in the way.
func test_storeys_of_a_house_with_own_rooms() -> void:
	if not HomeRules.available():
		return
	var storeys := HomeRules.house_storeys(HOUSE)
	assert_eq(storeys.size(), 3)
	assert_eq(HomeRules.house_storeys(ADDRESS), [])
	assert_eq(HomeRules.house_storeys("haeuser/stadthaus_wohnen@1,2#0.4"), [])
	var core := _core()
	core.record("anna").leben["eigentum"][0]["adresse"] = HOUSE
	var id := 5
	var placed := 0
	var refused := 0
	for k: int in 100:
		var x := (k % 10) * 0.5 - 2.25
		var z := int(k / 10.0) * 0.9 - 4.0
		var act := {"art": "setzen", "teil": "stuhl_holz", "x": x, "z": z, "rot": 0}
		id += 1
		var msg := HomeMessage.change(id, "anna", act)
		msg["adresse"] = str(storeys[1]["adresse"])
		var got := core.handle(msg).filter(
			func(m: Dictionary) -> bool: return str(m["typ"]) == HomeMessage.WOHNUNG_STAND
		)
		placed += got.size()
		refused += 1 - got.size()
	assert_true(placed > 0 and refused > 40, "%d placed, %d refused" % [placed, refused])
	var up: Dictionary = core.homes_state["eintraege"]["anna|%s+1" % HOUSE]
	assert_eq((up["moebel"] as Array).size(), placed)
	assert_false((core.homes_state["eintraege"] as Dictionary).has("anna|" + HOUSE))


## A house that is only sold whole is open to everybody: a visitor sees the owner's furniture,
## without the storage, and cannot change anything. Flats and houses of others stay closed.
func test_whole_house_shows_the_owners_furniture_to_visitors() -> void:
	if not HomeRules.available():
		return
	var house := "altstadt/haus_fachwerk@10,20#0.3"
	var core := _core()
	core.record("anna").leben["eigentum"][0]["adresse"] = house
	core.handle(GameMessage.hello(2, "ben", "Ben"))
	core.record("ben").wallet.book(20000, "test", 0.0)
	var typ := FlatHome.model_of(house, Vector2(9.0, 9.0))
	var first := HomeMessage.fetch(3, "anna", "anna", typ)
	first["adresse"] = house
	core.handle(first)
	var visit := HomeMessage.fetch(4, "ben", "anna", typ)
	visit["adresse"] = house
	var seen: Dictionary = core.handle(visit)[0]
	assert_eq(str(seen["typ"]), HomeMessage.WOHNUNG_STAND, str(seen.get("text", "")))
	assert_false(seen.has("lager"), "the storage stays private")
	var put := HomeMessage.change(5, "ben", {"art": "setzen", "teil": "stuhl_holz"}, typ)
	put["adresse"] = house
	assert_eq(str(core.handle(put)[0]["typ"]), GameMessage.FEHLER, "only the owner furnishes")
	for closed: String in [ADDRESS, "altstadt/haus_fachwerk@90,20#0.3"]:
		visit = HomeMessage.fetch(6, "ben", "anna", typ)
		visit["adresse"] = closed
		assert_eq(str(core.handle(visit)[0]["typ"]), GameMessage.FEHLER, closed)
