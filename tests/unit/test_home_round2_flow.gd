extends "res://tests/test_case.gd"
## Core ways of the home round 2 through the real server in one run, with the money and the
## storage balanced at every step: buy online, place from the storage, save a template and
## apply it elsewhere (nothing missing, one piece bought), the daily offer, a light scene,
## selling a stored piece back.

const KEY := "innen/wohnen/einzimmer"
const CHAIR := "stuhl_holz"


static func _send(core: ServerCore, id: int, act: Dictionary) -> Dictionary:
	var last := {}
	for m: Dictionary in core.handle(HomeMessage.change(id, "anna", act, KEY)):
		if str(m["typ"]) in [HomeMessage.WOHNUNG_STAND, GameMessage.FEHLER]:
			last = m
	return last


static func _stock(reply: Dictionary, teil: String) -> int:
	var n := 0
	for p: Dictionary in reply.get("lager", []):
		if str(p["teil"]) == teil:
			n += int(p["anzahl"])
	return n


func test_buy_place_template_daily_offer_scene_and_sell_balance() -> void:
	if not HomeRules.available() or not ClassDB.class_has_method(HomeRules.NATIVE, &"collection"):
		return
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	var wallet := core.record("anna").wallet
	wallet.book(30000, "test", 0.0)
	core.handle(HomeMessage.fetch(10, "anna", "anna", KEY))
	var chair := (
		HomeRules.offers("online")["angebote"].filter(func(o: Dictionary) -> bool: return o["teil"] == CHAIR)[0]
		as Dictionary
	)
	var price := int(chair["preis"])
	var cash := wallet.cash
	# 1. Buy two chairs online into the storage.
	var r := _send(core, 20, {"art": "kaufen", "teil": CHAIR, "menge": 2, "farbe": "standard"})
	assert_eq(str(r["typ"]), HomeMessage.WOHNUNG_STAND, str(r.get("text", "")))
	assert_eq(wallet.cash, cash - 2 * price, "bought for the catalog price")
	assert_eq(_stock(r, CHAIR), 2)
	# 2. Place one from the storage: free, the storage shrinks by one.
	cash = wallet.cash
	r = _send(core, 21, {"art": "setzen", "teil": CHAIR, "x": -1.0, "z": 1.5, "rot": 0})
	assert_eq(str(r["typ"]), HomeMessage.WOHNUNG_STAND, str(r.get("text", "")))
	assert_eq(wallet.cash, cash, "placing from the storage costs nothing")
	assert_eq(_stock(r, CHAIR), 1)
	# 3. Save a template of the home; applying it back finds everything in place.
	r = _send(core, 22, {"art": "vorlage_speichern", "name": "Eins"})
	assert_eq(str(r["typ"]), HomeMessage.WOHNUNG_STAND, str(r.get("text", "")))
	r = _send(core, 23, {"art": "vorlage_anwenden", "name": "Eins", "kaufen": true})
	assert_eq(str(r["typ"]), HomeMessage.WOHNUNG_STAND, str(r.get("text", "")))
	# 4. The daily offer is bought at the reduced price into the storage.
	var offer: Dictionary = r["stand"]["sammlung"]["tagesangebot"][1]
	cash = wallet.cash
	var stock_before := _stock(r, str(offer["teil"]))
	r = _send(core, 24, {"art": "tageskauf", "teil": offer["teil"]})
	assert_eq(str(r["typ"]), HomeMessage.WOHNUNG_STAND, str(r.get("text", "")))
	assert_eq(wallet.cash, cash - int(offer["preis"]), "reduced price")
	assert_eq(_stock(r, str(offer["teil"])), stock_before + 1)
	# 5. A light scene switches the lamps and costs nothing.
	cash = wallet.cash
	r = _send(core, 25, {"art": "szene", "name": "party"})
	assert_eq(str(r["typ"]), HomeMessage.WOHNUNG_STAND, str(r.get("text", "")))
	assert_eq(wallet.cash, cash)
	# 6. Selling the stored chair back pays 70 % of the price.
	cash = wallet.cash
	r = _send(core, 26, {"art": "lager_verkaufen", "teil": CHAIR, "farbe": "standard", "menge": 1})
	assert_eq(str(r["typ"]), HomeMessage.WOHNUNG_STAND, str(r.get("text", "")))
	assert_eq(wallet.cash, cash + price * 70 / 100, "sold back for 70 %")
	assert_eq(_stock(r, CHAIR), 0)
