extends "res://tests/test_case.gd"
## Pets on the server: message, adoption with fee, feeding from the inventory, taking along
## (others see it), saving and loading.

const ID := GameMessage.LOCAL_PLAYER
const GUEST := "gast-1"

var _now: int = 1_800_000_000


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return _now
	core.handle(GameMessage.hello(1, ID))
	return core


func _adopt(core: ServerCore, art: String, name: String) -> Array[Dictionary]:
	return core.handle(
		PetMessage.act(2, ID, "adoptieren", "", {"art": art, "name": name, "fell": 1})
	)


func _count(core: ServerCore, item: String) -> int:
	for entry: Variant in core.record(ID).leben.get("inventar", []):
		if str((entry as Dictionary)["id"]) == item:
			return int(entry["anzahl"])
	return 0


func test_message_is_valid_with_and_without_wish() -> void:
	assert_eq(GameMessage.problem(PetMessage.act(1, ID, "streicheln", "t1")), "")
	var adopt := PetMessage.act(1, ID, "adoptieren", "", {"art": "katze", "name": "Mia", "fell": 0})
	assert_eq(GameMessage.problem(adopt), "")
	assert_eq(adopt["fell"], 0)
	adopt["fell"] = "rot"
	assert_true(not GameMessage.problem(adopt).is_empty(), "fell must be a number")


func test_adoption_charges_and_comes_back_in_the_state() -> void:
	if not PetRules.available():
		return
	var core := _core()
	var cash := core.record(ID).wallet.cash
	var out := _adopt(core, "katze", "Mia")
	assert_eq(out[0]["typ"], GameMessage.GELD_GEAENDERT)
	assert_eq(int(out[0]["betrag"]), -int(PetRules.kind("katze")["preis"]))
	assert_eq(core.record(ID).wallet.cash, cash - int(PetRules.kind("katze")["preis"]))
	assert_eq(out[-1]["typ"], PetMessage.HAUSTIER_STAND)
	var state: Dictionary = out[-2]["zustand"]
	assert_eq(str(state["tiere"]["liste"][0]["name"]), "Mia")
	assert_eq(_count(core, "tierfutter"), 2, "starter food")
	assert_eq(_count(core, "leine"), 1, "a cat goes on the leash")
	assert_true(core.dirty)


func test_refusals_change_nothing() -> void:
	if not PetRules.available():
		return
	var core := _core()
	core.record(ID).wallet.cash = 10
	var out := _adopt(core, "esel", "Grauchen")
	assert_eq(out[0]["typ"], GameMessage.FEHLER)
	assert_eq(str(out[0]["text"]), PetDesk.NO_CASH)
	assert_true(core.record(ID).tiere.is_empty())
	out = core.handle(PetMessage.act(3, ID, "zaubern", "t1"))
	assert_eq(out[0]["typ"], GameMessage.FEHLER)


func test_feeding_uses_the_food_and_petting_cheers_up() -> void:
	if not PetRules.available():
		return
	var core := _core()
	_adopt(core, "hund", "Bello")
	_now += 6 * 3600
	core.handle(PetMessage.act(4, ID, "fuettern", "t1", {"gegenstand": "tierfutter"}))
	assert_eq(_count(core, "tierfutter"), 1)
	var before := PetRules.view(core.record(ID).tiere, _now)
	core.handle(PetMessage.act(5, ID, "streicheln", "t1"))
	var after := PetRules.view(core.record(ID).tiere, _now)
	assert_true(after["liste"][0]["zuneigung"] > before["liste"][0]["zuneigung"])


func test_the_pet_along_is_shown_to_others() -> void:
	if not PetRules.available():
		return
	var core := _core()
	core.handle(GameMessage.hello(1, GUEST))
	core.profiles.take()
	_adopt(core, "igel", "Stachel")
	assert_eq(core.profiles.take().size(), 0, "a pet at home is nobody's business")
	core.handle(PetMessage.act(3, ID, "mitnehmen", "t1"))
	var mail := core.profiles.take()
	assert_eq(mail.size(), 1)
	assert_eq(str(mail[0]["spieler_id"]), GUEST)
	assert_eq(str(mail[0]["avatar"]["tier"]["art"]), "igel")
	assert_eq(str(mail[0]["avatar"]["tier"]["name"]), "Stachel")


func test_pets_survive_saving_and_loading() -> void:
	if not PetRules.available():
		return
	var core := _core()
	_adopt(core, "maus", "Pieps")
	core.handle(PetMessage.act(3, ID, "umbenennen", "t1", {"name": "Krümel"}))
	var saved := core.record(ID).to_dict(true)
	var loaded := ServerSections.sanitize(JSON.parse_string(JSON.stringify(saved)))
	var other := _core()
	other.record(ID).restore(loaded)
	var view := PetRules.view(other.record(ID).tiere, _now)
	assert_eq(str(view["liste"][0]["name"]), "Krümel")
	assert_eq(str(view["liste"][0]["art"]), "maus")


func test_phone_fetches_all_pets_with_settled_needs() -> void:
	if not PetRules.available():
		return
	var core := _core()
	_adopt(core, "hund", "Bello")
	_now += 3600
	var out := core.handle(PetMessage.fetch(9, ID))
	assert_eq(out.size(), 1)
	assert_eq(out[0]["typ"], PetMessage.HAUSTIER_STAND)
	assert_eq(int(out[0]["anfrage_id"]), 9)
	assert_eq(GameMessage.problem(out[0]), "")
	var pets: Dictionary = out[0]["tiere"]
	assert_eq(int(pets["zeit"]), _now)
	var bello: Dictionary = pets["liste"][0]
	assert_eq(str(bello["aufenthalt"]), "daheim")
	assert_eq(float(bello["hunger"]), 30.0)
	assert_true("fuettern" in bello["aktionen"] and "aufenthalt" in bello["aktionen"])


func test_phone_changes_follow_the_game_rules() -> void:
	if not PetRules.available():
		return
	var core := _core()
	_adopt(core, "katze", "Mia")
	var out := core.handle(PetMessage.change(3, ID, "t1", "fuettern"))
	assert_eq(_count(core, "tierfutter"), 1, "food from the inventory")
	assert_eq(out[-1]["typ"], PetMessage.HAUSTIER_STAND, "the apps learn of the change")
	core.handle(PetMessage.change(4, ID, "t1", "umbenennen", "Minka"))
	core.handle(PetMessage.change(5, ID, "t1", "aufenthalt", "dabei"))
	var view := PetRules.view(core.record(ID).tiere, _now)
	assert_eq(str(view["liste"][0]["name"]), "Minka")
	assert_eq(str(view["liste"][0]["ort"]), "dabei")
	out = core.handle(PetMessage.change(6, ID, "t1", "streicheln"))
	assert_eq(out[0]["typ"], GameMessage.FEHLER)
	assert_eq(str(out[0]["text"]), PetDesk.ONLY_IN_GAME)


func test_game_changes_reach_the_phone_and_it_may_ask() -> void:
	assert_true(PetMessage.HAUSTIER_HOLEN in CompanionDesk.ALLOWED)
	assert_true(PetMessage.HAUSTIER_AENDERN in CompanionDesk.ALLOWED)
	assert_true(PetMessage.HAUSTIER_STAND in CompanionDesk.EVENTS)
	assert_eq(GameMessage.problem(PetMessage.change(1, ID, "t1", "aufenthalt", "daheim")), "")
	if not PetRules.available():
		return
	var core := _core()
	var out := _adopt(core, "igel", "Stachel")
	assert_eq(out[-1]["typ"], PetMessage.HAUSTIER_STAND)
