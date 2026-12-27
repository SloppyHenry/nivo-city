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


func test_message_of_a_resident_carries_their_name() -> void:
	if not RelationRules.available() or not PhoneRules.available():
		return
	var core := _core()
	var player := core.record(ID)
	RelationRules.know(player.beziehungen, KEY, 5)
	var name := str(RelationRules.contacts(player.beziehungen)[0]["name"])
	assert_false(name.is_empty() or name == KEY)
	var out := PhoneDesk.note(core, player, KEY, "Hallo")
	assert_eq(out[0]["nachricht"]["name"], name)
	assert_eq(PhoneDesk.mailbox(core, player)["post"]["namen"][KEY], name)


func test_a_new_contact_reaches_the_apps_at_once() -> void:
	if not RelationRules.available():
		return
	var core := _core()
	var player := core.record(ID)
	RelationRules.know(player.beziehungen, KEY, 5)
	var news := ResidentDesk.contact_news(core, player)
	assert_eq(GameMessage.problem(news), "")
	assert_eq(news["typ"], LifeMessage.LEBEN_GEAENDERT)
	assert_true(JSON.stringify(news).contains(KEY))


func _spawn_city(count: int = 20) -> CityLife:
	var life := CityLife.new()
	var spawner := CitizenSpawner.new()
	spawner.bodiless = true
	spawner.headless = true
	spawner.recycle = false
	life.add_child(spawner)
	life.citizens = spawner
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	spawner.spawn(count, TestRealCity.walks().graph, TestRealCity.controller(), rng)
	return life


func _move_player(core: ServerCore, pos: Vector2, place: Dictionary = {}) -> void:
	var msg := GameMessage.movement(99, ID, pos, 0.0, PlayerModeSwitch.Mode.FUSS)
	msg["sprung"] = 1
	if not place.is_empty():
		msg["ort"] = place
	core.handle(msg)


func test_talk_answers_for_ten_different_citizens() -> void:
	if not RelationRules.available() or not ClassDB.class_exists(&"CrowdSimNative"):
		return
	var life := _spawn_city(20)
	ResidentDesk.life = life
	var core := _core()
	var talk := ResidentTalk.new()
	talk.life = life
	var answered := 0
	for i: int in 10:
		var c := life.citizens.citizens[i]
		var who := talk.key_of(i)
		_move_player(core, Vector2(c.position.x, c.position.z))
		var out := core.handle(ResidentMessage.ask(10 + i, ID, who))
		if out[0]["typ"] == ResidentMessage.BEWOHNER_ANTWORT:
			answered += 1
			assert_false(str(out[0]["name"]).is_empty())
			assert_false(str(out[0]["tut"]).is_empty())
	assert_eq(answered, 10, "all ten citizens should answer")
	ResidentDesk.life = null
	talk.free()
	life.free()


func test_talk_uses_walker_id_and_splits_not_found_and_too_far() -> void:
	if not RelationRules.available() or not ClassDB.class_exists(&"CrowdSimNative"):
		return
	var life := _spawn_city(12)
	ResidentDesk.life = life
	var core := _core()
	var talk := ResidentTalk.new()
	talk.life = life
	var c := life.citizens.citizens[0]
	var saved_id := c.brain.walker_id
	c.brain.walker_id = 42
	assert_eq(talk.key_of(0), "bew:42", "must use walker_id, not list index")
	c.brain.walker_id = saved_id
	_move_player(core, Vector2(c.position.x, c.position.z))
	var missing := core.handle(ResidentMessage.ask(30, ID, "bew:999999"))
	assert_eq(missing[0]["typ"], GameMessage.FEHLER)
	assert_eq(missing[0]["text"], ResidentDesk.NOT_FOUND)
	_move_player(core, Vector2(c.position.x + 25.0, c.position.z))
	var far := core.handle(ResidentMessage.ask(31, ID, talk.key_of(0)))
	assert_eq(far[0]["typ"], GameMessage.FEHLER)
	assert_eq(far[0]["text"], ResidentDesk.TOO_FAR)
	assert_true(ResidentDesk.NOT_FOUND != ResidentDesk.TOO_FAR)
	ResidentDesk.life = null
	talk.free()
	life.free()


func test_talk_works_after_subway_ride_and_leaving_house() -> void:
	if not RelationRules.available() or not ClassDB.class_exists(&"CrowdSimNative"):
		return
	var life := _spawn_city(12)
	ResidentDesk.life = life
	var core := _core()
	var talk := ResidentTalk.new()
	talk.life = life
	var c := life.citizens.citizens[3]
	var at := Vector2(c.position.x, c.position.z)
	_move_player(core, at + Vector2(80.0, 0.0), MetroPlace.in_train(1, 0, 0, Vector3.ZERO))
	_move_player(
		core,
		at + Vector2(20.0, 0.0),
		MetroPlace.in_station(Vector3(at.x, 0.0, at.y), Vector3(at.x, -4.0, at.y))
	)
	_move_player(core, at)
	var after_metro := core.handle(ResidentMessage.ask(40, ID, talk.key_of(3)))
	assert_eq(after_metro[0]["typ"], ResidentMessage.BEWOHNER_ANTWORT)
	_move_player(core, at + Vector2(1.0, 0.0), {"gebaeude": "haus@10,10", "stock": 0})
	_move_player(core, at)
	var after_house := core.handle(ResidentMessage.ask(41, ID, talk.key_of(3)))
	assert_eq(after_house[0]["typ"], ResidentMessage.BEWOHNER_ANTWORT)
	ResidentDesk.life = null
	talk.free()
	life.free()
