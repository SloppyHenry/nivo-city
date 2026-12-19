extends "res://tests/test_case.gd"
## Mood through the real server: lamp colour and brightness, light scenes, a neon sign with
## an own text (length and the word block list are checked on the server), and what the
## owner changes is what the server stores.

const KEY := "innen/wohnen/einzimmer"


static func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.record("anna").wallet.book(50000, "test", 0.0)
	core.handle(HomeMessage.fetch(10, "anna", "anna", KEY))
	return core


static func _send(core: ServerCore, act: Dictionary) -> Dictionary:
	var out := core.handle(HomeMessage.change(30, "anna", act, KEY))
	for m: Dictionary in out:
		if (
			str(m["spieler_id"]) == "anna"
			and str(m["typ"]) in [HomeMessage.WOHNUNG_STAND, GameMessage.FEHLER]
		):
			return m
	return {}


static func _lamp(core: ServerCore) -> String:
	for m: Dictionary in core.homes_state["eintraege"]["anna"]["moebel"]:
		if str(HomeUseDesk.usage().get(str(m["teil"]), "")) == "lampe":
			return str(m["uid"])
	return ""


func test_lamp_colour_and_brightness_are_stored_and_clamped() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var uid := _lamp(core)
	assert_true(not uid.is_empty(), "the starter flat has a lamp")
	var r := _send(core, {"art": "licht", "uid": uid, "farbe": "pink", "hell": 500})
	assert_eq(str(r["typ"]), HomeMessage.WOHNUNG_STAND)
	assert_eq(str(r["stand"]["licht"][uid]["farbe"]), "pink")
	assert_eq(int(r["stand"]["licht"][uid]["hell"]), 100, "brightness is clamped")
	assert_eq(
		str(_send(core, {"art": "licht", "uid": uid, "farbe": "braun"})["typ"]), GameMessage.FEHLER
	)


func test_scenes_switch_lamps_and_a_saved_scene_returns() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var uid := _lamp(core)
	var r := _send(core, {"art": "szene", "name": "party"})
	assert_true(uid in r["stand"]["an"], "party switches the lamps on")
	assert_eq(int(r["stand"]["licht"][uid]["hell"]), 100)
	_send(core, {"art": "szene_speichern", "name": "Lesen"})
	r = _send(core, {"art": "szene", "name": "aus"})
	assert_true(not uid in r["stand"]["an"], "off")
	r = _send(core, {"art": "szene", "name": "Lesen"})
	assert_true(uid in r["stand"]["an"], "the saved scene returns")


func test_neon_sign_text_is_checked_on_the_server() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	var put := _send(
		core, {"art": "setzen", "teil": "wand_neonschild_herz", "x": 0.0, "z": 0.0, "ort": "auto"}
	)
	var uid := ""
	for m: Dictionary in put.get("stand", {}).get("moebel", []):
		if str(m["teil"]) == "wand_neonschild_herz":
			uid = str(m["uid"])
	assert_true(not uid.is_empty(), "the sign is placed: " + str(put.get("text", "")))
	var good := _send(core, {"art": "schild", "uid": uid, "text": "Hallo ♥", "farbe": "cyan"})
	assert_eq(str(good["stand"]["schilder"][uid]["text"]), "Hallo ♥")
	var long := "Das ist viel zu lang fuer ein Schild"
	for bad: String in [long, "du Arsch", "", "<b>x</b>"]:
		var r := _send(core, {"art": "schild", "uid": uid, "text": bad, "farbe": "pink"})
		assert_eq(str(r["typ"]), GameMessage.FEHLER, bad)
