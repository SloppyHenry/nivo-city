extends "res://tests/test_case.gd"
## Collecting through the real server: the daily offer comes with the home state, buying takes
## the reduced price into the storage once per piece and day, a piece outside the offer is
## refused, and the money and storage balance.

const KEY := "innen/wohnen/einzimmer"


static func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.record("anna").wallet.book(50000, "test", 0.0)
	return core


static func _stand(core: ServerCore) -> Dictionary:
	var out := core.handle(HomeMessage.fetch(10, "anna", "anna", KEY))
	return out[0]["stand"]


static func _buy(core: ServerCore, teil: String) -> Dictionary:
	var act := {"art": "tageskauf", "teil": teil, "tag": 1}
	for m: Dictionary in core.handle(HomeMessage.change(11, "anna", act, KEY)):
		if str(m["typ"]) in [HomeMessage.WOHNUNG_STAND, GameMessage.FEHLER]:
			return m
	return {}


func test_the_daily_offer_is_bought_once_with_a_balanced_book() -> void:
	if not HomeRules.available() or not ClassDB.class_has_method(HomeRules.NATIVE, &"collection"):
		return
	var core := _core()
	var offer: Array = _stand(core)["sammlung"]["tagesangebot"]
	assert_eq(offer.size(), 3)
	var first: Dictionary = offer[1]
	var before := core.record("anna").wallet.cash
	var r := _buy(core, str(first["teil"]))
	assert_eq(str(r["typ"]), HomeMessage.WOHNUNG_STAND, str(r.get("text", "")))
	assert_eq(core.record("anna").wallet.cash, before - int(first["preis"]), "reduced price paid")
	assert_true(int(first["preis"]) < int(first["normal"]))
	var stored := 0
	for p: Dictionary in r["lager"]:
		if str(p["teil"]) == str(first["teil"]):
			stored += int(p["anzahl"])
	assert_eq(stored, 1, "delivered into the storage")
	assert_true(bool(r["stand"]["sammlung"]["tagesangebot"][1]["gekauft"]))
	assert_eq(str(_buy(core, str(first["teil"]))["typ"]), GameMessage.FEHLER, "once per day")
	assert_eq(core.record("anna").wallet.cash, before - int(first["preis"]), "nothing booked twice")
	assert_eq(str(_buy(core, "sofa_schrott")["typ"]), GameMessage.FEHLER, "not in the offer")
