extends "res://tests/test_case.gd"
## Visits through the real server ([HomeVisitDesk]): a stranger is refused, rings, the owner
## opens, the visitor gets in and rates, the owner gains standing; "alle" lets anyone in.

const KEY := "innen/wohnen/einzimmer"


static func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	for p: String in ["anna", "ben", "carl"]:
		core.handle(GameMessage.hello(1, p, p.capitalize()))
	core.handle(HomeMessage.fetch(2, "anna", "anna", KEY))
	return core


static func _find(out: Array[Dictionary], to: String, typ: String) -> Dictionary:
	for m: Dictionary in out:
		if str(m["spieler_id"]) == to and str(m["typ"]) == typ:
			return m
	return {}


func test_ring_open_visit_and_rate() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var out := core.handle(HomeMessage.fetch(3, "ben", "anna", KEY))
	assert_eq(str(out[0]["typ"]), GameMessage.FEHLER, "strangers do not just walk in")
	out = core.handle(HomeMessage.visit(4, "ben", "klingeln", {"besitzer": "anna"}))
	var ben := _find(out, "ben", HomeMessage.BESUCH_STAND)
	assert_eq(str(ben["besuch"]["ergebnis"]), "wartet")
	var anna := _find(out, "anna", HomeMessage.BESUCH_STAND)
	assert_eq(str(anna["besuch"]["besucher_name"]), "Ben", "the owner hears the bell")
	out = core.handle(HomeMessage.visit(5, "anna", "einlassen", {"besucher": "ben"}))
	assert_eq(str(_find(out, "ben", HomeMessage.BESUCH_STAND)["besuch"]["ergebnis"]), "herein")
	out = core.handle(HomeMessage.fetch(6, "ben", "anna", KEY))
	assert_eq(str(out[0]["typ"]), HomeMessage.WOHNUNG_STAND, "now ben sees the home")
	var before := int(core.record("anna").leben["ruf"]["ansehen"])
	out = core.handle(HomeMessage.visit(7, "ben", "bewerten", {"besitzer": "anna", "wert": "5"}))
	assert_eq(str(_find(out, "ben", HomeMessage.BESUCH_STAND)["besuch"]["ergebnis"]), "bewertet")
	assert_true(int(core.record("anna").leben["ruf"]["ansehen"]) > before, "standing for the owner")
	var value := HomeRules.home_value(core.homes_state, "anna", "anna")
	assert_almost_eq(float(value["sterne"]), 5.0, 0.01, "the rating counts in the value")


func test_open_to_everyone() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var out := core.handle(
		HomeMessage.visit(3, "carl", "bewerten", {"besitzer": "anna", "wert": "1"})
	)
	assert_eq(str(out[0]["typ"]), GameMessage.FEHLER, "no rating without a visit")
	core.handle(HomeMessage.visit(4, "anna", "recht", {"wert": "alle"}))
	out = core.handle(HomeMessage.visit(5, "carl", "klingeln", {"besitzer": "anna"}))
	assert_eq(str(_find(out, "carl", HomeMessage.BESUCH_STAND)["besuch"]["ergebnis"]), "herein")


func test_ring_at_a_house_door_reaches_who_lives_there() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var house := ServerHomes.home_id(core.record("anna").leben)
	if house.is_empty():
		return
	var out := core.handle(HomeMessage.visit(3, "carl", "klingeln", {"haus": house}))
	var anna := _find(out, "anna", HomeMessage.BESUCH_STAND)
	var ben := _find(out, "ben", HomeMessage.BESUCH_STAND)
	assert_false(anna.is_empty() and ben.is_empty(), "a resident hears the bell")
