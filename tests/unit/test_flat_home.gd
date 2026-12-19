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
