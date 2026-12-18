extends "res://tests/test_case.gd"
## Shops for the phone (`laeden_holen` → `laeden`) and the admin's shop settings
## (`laeden`, `laeden_preis_prozent`).

const TEST_SHOPS := preload("res://tests/unit/test_shops.gd")

var _core: ServerCore
var _out: Array[Dictionary] = []


func before_each() -> void:
	_out.clear()
	_core = ServerCore.new()
	_core.wall_clock = func() -> int: return 1_800_000_000
	_core.handle(GameMessage.hello(1, "anna", "Anna"))
	if ShopRules.available():
		ShopDesk.share(_core, ShopMap.of(TEST_SHOPS._city()))


func test_settings_have_defaults_and_take_only_valid_values() -> void:
	assert_eq(ShopSettings.of(_core), {"an": true, "preis_prozent": 100})
	ShopSettings.apply_admin(_core, {"laeden": false, "laeden_preis_prozent": 250.0})
	assert_eq(ShopSettings.of(_core), {"an": false, "preis_prozent": 250})
	ShopSettings.apply_admin(_core, {"laeden": "ja", "laeden_preis_prozent": 5})
	assert_eq(ShopSettings.of(_core), {"an": false, "preis_prozent": 250}, "falsch bleibt")
	ShopSettings.apply_admin(_core, {"laeden_preis_prozent": 1001})
	assert_eq(int(ShopSettings.of(_core)["preis_prozent"]), 250)


func test_the_phone_gets_every_place_with_name_and_opening_state() -> void:
	if not ShopRules.available():
		return
	var player := _core.record("anna")
	var out := ShopDesk.answer(_core, ShopMessage.fetch(4, "anna"), player)
	assert_eq(out.size(), 1)
	var msg := out[0]
	assert_eq(msg["typ"], ShopMessage.LAEDEN)
	assert_eq(GameMessage.problem(JSON.parse_string(JSON.stringify(msg))), "")
	var shops: Dictionary = msg["laeden"]
	assert_eq(shops["an"], true)
	var places: Array = shops["orte"]
	assert_eq(places.size(), ShopDesk.shops_of(_core).sites.size())
	for p: Dictionary in places:
		for key: String in ["id", "art", "name", "x", "z", "offen"]:
			assert_true(p.has(key), "Feld %s" % key)
	assert_true((shops["arten"] as Array).size() >= 7, "Sortiment für die App")


func test_admin_prices_reach_the_till_and_the_view() -> void:
	if not ShopRules.available() or not LifeRules.available():
		return
	var player := _core.record("anna")
	ShopSettings.apply_admin(_core, {"laeden_preis_prozent": 200})
	var ramen := _site(ShopDesk.shops_of(_core), "ramen")
	player.move_to(Vector2(float(ramen["x"]), float(ramen["z"])), 0.0, player.mode, 0.0)
	var cash := player.wallet.cash
	ShopDesk.answer(_core, ShopMessage.buy(5, "anna", ramen["id"], "ramen", 1), player)
	assert_eq(player.wallet.cash, cash - 18, "doppelter Preis")
	var view := LifeDesk.view(_core, player)
	assert_eq(int(view["laeden"]["preis_prozent"]), 200)
	assert_eq(str(view["inventar"][0]["name"]), "Ramen-Schale", "Name für das Handy")
	ShopSettings.apply_admin(_core, {"laeden": false})
	var shut := ShopDesk.answer(_core, ShopMessage.buy(6, "anna", ramen["id"], "ramen", 1), player)
	assert_eq(str(shut[-1]["text"]), ShopSettings.CLOSED_TEXT)


func test_the_phone_may_ask_and_gets_the_answer_alone() -> void:
	assert_true(CompanionDesk.ALLOWED.has(ShopMessage.LAEDEN_HOLEN), "erlaubt")
	assert_true(ShopMessage.PRIVATE.has(ShopMessage.LAEDEN), "nur für die App")
	var hub := ServerHub.new(_core)
	var desk := CompanionDesk.new(hub, func(m: Dictionary) -> void: _out.append(m))
	desk.take({"typ": "companion_an", "konto": "bert", "nick": "Bert", "verbindung": 2})
	_out.clear()
	var ask := {"typ": ShopMessage.LAEDEN_HOLEN, "anfrage_id": 9.0}
	desk.take({"typ": "companion_anfrage", "konto": "bert", "verbindung": 2.0, "nachricht": ask})
	assert_eq(_out.size(), 1)
	var expected := ShopMessage.LAEDEN if ShopRules.available() else GameMessage.FEHLER
	assert_eq(_out[0]["nachricht"]["typ"], expected)


static func _site(map: ShopMap, kind: String) -> Dictionary:
	for s: Dictionary in map.sites:
		if str(s["art"]) == kind:
			return s
	return {}


func test_schema_and_protocol_name_the_shop_messages() -> void:
	var text := FileAccess.get_file_as_string("res://docs/companion/messages.schema.json")
	var schema: Variant = JSON.parse_string(text)
	assert_true(schema is Dictionary, "Schema lesbar")
	var defs: Dictionary = schema["$defs"]
	for type: String in [ShopMessage.LAEDEN_HOLEN, ShopMessage.LAEDEN]:
		assert_true(defs.has(type), "Schema kennt %s" % type)
		assert_true(
			(schema["oneOf"] as Array).has({"$ref": "#/$defs/" + type}), "%s in oneOf" % type
		)
	var protocol := FileAccess.get_file_as_string("res://docs/companion/PROTOCOL.md")
	for word: String in [ShopSettings.KEY_ON, ShopSettings.KEY_PERCENT, ShopMessage.LAEDEN_HOLEN]:
		assert_true(protocol.contains("`%s`" % word), word)
