extends "res://tests/test_case.gd"
## Furniture storage through the real server: buying online and in the furniture store,
## placing from the storage, storing, selling from it, the phone answers and that closing
## the editor ends taking back. Money and pieces are counted after every step.

const KEY := "innen/wohnen/einzimmer"
const CHAIR := "stuhl_holz"
const SPOT := {"art": "setzen", "teil": CHAIR, "x": -0.9, "z": 1.0, "rot": 0}


static func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.record("anna").wallet.book(5000, "test", 0.0)
	core.handle(HomeMessage.fetch(2, "anna", "anna", KEY))
	return core


static func _change(core: ServerCore, id: int, action: Dictionary) -> Dictionary:
	var out := core.handle(HomeMessage.change(id, "anna", action, KEY))
	for m: Dictionary in out:
		if str(m["typ"]) in [HomeMessage.WOHNUNG_STAND, GameMessage.FEHLER]:
			if str(m["spieler_id"]) == "anna":
				return m
	return {}


static func _stock(reply: Dictionary, teil: String) -> int:
	var n := 0
	for p: Dictionary in reply.get("lager", []):
		if str(p["teil"]) == teil:
			n += int(p["anzahl"])
	return n


static func _price(teil: String) -> int:
	for o: Dictionary in HomeRules.offers()["angebote"]:
		if str(o["teil"]) == teil:
			return int(o["preis"])
	return -1


func test_buy_place_store_and_sell_balance_money_and_pieces() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var anna := core.record("anna")
	var start := anna.wallet.cash
	var price := _price(CHAIR)
	assert_true(price > 0, "the chair is on offer")
	var buy := {"art": "kaufen", "teil": CHAIR, "menge": 2, "weg": "geschaeft"}
	var r := _change(core, 3, buy)
	assert_eq(_stock(r, CHAIR), 2, "delivered into the storage")
	assert_eq(anna.wallet.cash, start - 2 * price, "paid online (the way is forced)")
	r = _change(core, 4, SPOT)
	assert_eq(_stock(r, CHAIR), 1, "placing takes one from the storage")
	assert_eq(anna.wallet.cash, start - 2 * price, "and costs nothing")
	var uid := "m%d" % (int(r["stand"]["naechste_id"]) - 1)
	r = _change(core, 5, {"art": "einlagern", "uid": uid})
	assert_eq(_stock(r, CHAIR), 2, "stored again")
	r = _change(core, 6, {"art": "lager_verkaufen", "teil": CHAIR, "farbe": "standard"})
	assert_eq(_stock(r, CHAIR), 1, "one sold from the storage")
	var refund := price * 70 / 100
	assert_eq(anna.wallet.cash, start - 2 * price + refund, "the sale paid 70 %")
	var again := ServerCore.new()
	WorldStore.apply(again, JSON.parse_string(JSON.stringify(WorldStore.capture(core))))
	assert_eq(_stock({"lager": HomePhone.storage(again, "anna")}, CHAIR), 1, "saved and loaded")


func test_the_furniture_store_delivers_into_the_storage() -> void:
	if not HomeRules.available() or not ShopRules.available():
		return
	var core := _core()
	var anna := core.record("anna")
	ShopDesk.share(core, ShopMap.of(_city()))
	var site := {}
	for s: Dictionary in ShopDesk.shops_of(core).sites:
		if str(s["art"]) == ShopRules.FURNITURE:
			site = s
	assert_false(site.is_empty(), "the city has a furniture store")
	anna.move_to(Vector2(float(site["x"]), float(site["z"])), 0.0, anna.mode, 0.0)
	var map := ShopDesk.shops_of(core)
	var plan := StoreRules.plan(map.model_of(str(site["id"])), ShopRules.FURNITURE)
	var on_show: Array = (plan["faecher"] as Array).map(
		func(c: Dictionary) -> String: return c["ware"]
	)
	var piece: String = on_show.reduce(
		func(a: String, b: String) -> String: return a if _price(a) <= _price(b) else b
	)
	var i := on_show.find(piece)
	assert_true(_price(piece) > 0 and _price(piece) * 3 <= anna.wallet.cash, piece)
	var act := func(what: String, target: int, x: float, z: float) -> Array[Dictionary]:
		var spot := map.frame_of(str(site["id"])) * Vector3(x, 0, z)
		anna.move_to(Vector2(spot.x, spot.z), 0.0, anna.mode, 0.0)
		return StoreDesk.answer(
			core, StoreMessage.act(7, "anna", str(site["id"]), what, target, ""), anna
		)
	var c: Dictionary = plan["faecher"][i]
	core.clock.seconds = 0.0  # 21:00: closed
	var shut: Dictionary = act.call("nehmen", i, float(c["x"]), float(c["z"]))[-1]
	assert_eq(str(shut["code"]), ShopDesk.ERR_SHOP, "refusals come as shop errors")
	core.clock.seconds = 17.0 * 60.0  # 14:00: open
	var cash := anna.wallet.cash
	for k: int in 3:
		act.call("nehmen", i, float(c["x"]), float(c["z"]))
	var till: Array = plan["kassen"][0]["kunde"]
	act.call("auflegen", 0, float(till[0]), float(till[1]))
	var last := {}
	for m: Dictionary in act.call("bezahlen", -1, float(till[0]), float(till[1])):
		if str(m["typ"]) == HomeMessage.WOHNUNG_STAND:
			last = m
	assert_false(last.is_empty(), "the purchase went through")
	assert_eq(_stock(last, piece), 3, "three pieces delivered")
	assert_eq(anna.wallet.cash, cash - 3 * _price(piece), "at catalog price")


func test_the_phone_gets_catalog_flats_and_a_dry_run() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var anna := core.record("anna")
	var cat := HomePhone.answer(
		core, {"typ": HomeMessage.MOEBEL_KATALOG_HOLEN, "anfrage_id": 8}, anna
	)
	assert_eq(str(cat["typ"]), HomeMessage.MOEBEL_KATALOG)
	assert_false((cat["katalog"]["angebote"] as Array).is_empty(), "online offers")
	var flats := HomePhone.answer(core, {"typ": HomeMessage.WOHNUNGEN_HOLEN, "anfrage_id": 9}, anna)
	assert_true(bool((flats["liste"] as Array)[0]["einrichtbar"]), "the home can be furnished")
	var ask := {"typ": HomeMessage.WOHNUNG_PRUEFEN, "anfrage_id": 10, "aktion": SPOT}
	var dry := HomePhone.answer(core, ask, anna)
	assert_eq(str(dry["ergebnis"]["fehler"]), "", "the free spot passes")
	assert_eq(int(dry["ergebnis"]["kosten"]), _price(CHAIR), "and would be bought")
	var bad := SPOT.duplicate()
	bad["x"] = 99.0
	ask["aktion"] = bad
	var no := HomePhone.answer(core, ask, anna)
	assert_false(str(no["ergebnis"]["fehler"]).is_empty(), "outside the room: refused with reason")


func test_closing_the_editor_ends_taking_back() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var r := _change(core, 11, SPOT)
	var uid := "m%d" % (int(r["stand"]["naechste_id"]) - 1)
	_change(core, 12, {"art": "sitzung_ende"})
	var late := _change(core, 13, {"art": "zuruecknehmen", "ziel": uid})
	assert_eq(str(late["typ"]), GameMessage.FEHLER, "no taking back after closing")


static func _city() -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var models := ["laeden/moebelhaus", "haeuser/wohnhaus", "aemter/rathaus"]
	for i: int in 30:
		var b := GlbPlacement.new()
		var key: String = models[mini(i, 1 + i % 2)]
		b.group = key.get_slice("/", 0)
		b.model = key.get_slice("/", 1)
		b.transform = Transform3D(Basis.IDENTITY, Vector3(float(i) * 40.0, 0.0, 0.0))
		var at := Vector2(float(i) * 40.0, 0.0)
		b.footprint = PackedVector2Array(
			[at + Vector2(-5, -5), at + Vector2(5, -5), at + Vector2(5, 5), at + Vector2(-5, 5)]
		)
		out.append(b)
	return out
