extends "res://tests/test_case.gd"
## Residents on the server: message, relationships kept with the player and shown as contacts.

const ID := GameMessage.LOCAL_PLAYER
const KEY := "bew:7"


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, ID))
	return core


func test_message_is_valid_and_needs_the_resident() -> void:
	assert_eq(GameMessage.problem(ResidentMessage.ask(1, ID, KEY)), "")
	var bad := ResidentMessage.ask(1, ID, KEY)
	bad.erase("bewohner")
	assert_true(not GameMessage.problem(bad).is_empty())


func test_without_a_crowd_there_is_no_resident() -> void:
	ResidentDesk.life = null
	var out := _core().handle(ResidentMessage.ask(2, ID, KEY))
	assert_eq(out[0]["typ"], GameMessage.FEHLER)
	assert_eq(out[0]["code"], ResidentDesk.ERR)


func test_relationship_is_kept_with_the_player_and_becomes_a_contact() -> void:
	if not RelationRules.available():
		return
	var core := _core()
	var player := core.record(ID)
	assert_true(RelationRules.know(player.beziehungen, KEY, 5))
	RelationRules.change(player.beziehungen, KEY, 30, 6)
	assert_eq(RelationRules.state(player.beziehungen, KEY)["wort"], "freundlich")
	var again := PlayerRecord.new(ID)
	again.restore(ServerSections.sanitize(player.to_dict()))
	assert_eq(RelationRules.values(again.beziehungen)[KEY], 35)
	var view := {"kontakte": []}
	ResidentDesk.add_contacts(view, again)
	assert_eq(view["kontakte"].size(), 1)
	assert_eq(view["kontakte"][0]["art"], "bewohner")
	assert_true(str(view["kontakte"][0]["rolle"]).contains("freundlich"))


func test_answer_text_names_the_person_and_the_new_contact() -> void:
	var msg := {"name": "Eva Lang", "tut": "geht etwas essen", "wort": "neutral", "neu": 1}
	var text := ResidentTalk.answer_text(msg)
	assert_true(text.contains("Eva Lang") and text.contains("geht etwas essen"))
	assert_true(text.contains("Neuer Kontakt"))
