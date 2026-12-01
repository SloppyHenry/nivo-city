extends "res://tests/test_case.gd"
## Anmeldung ohne Passwort: Der Server vergibt beim ersten Beitritt ein Token und verlangt
## es danach; der Client hebt es je Server auf.

var _core: ServerCore


func before_each() -> void:
	_core = ServerCore.new()
	TokenStore.path = "user://test_server_tokens.json"
	DirAccess.remove_absolute(TokenStore.path)


func after_each() -> void:
	DirAccess.remove_absolute(TokenStore.path)
	TokenStore.path = TokenStore.PATH


func _hello(core: ServerCore, token: String = "", id: String = "anna") -> Dictionary:
	return core.handle(GameMessage.hello(1, id, id, token))[0]


func test_first_join_issues_a_long_random_token() -> void:
	var a := _hello(_core)
	var b := _hello(_core, "", "ben")
	assert_eq(a["typ"], "willkommen")
	assert_eq(str(a["token"]).length(), 64)
	assert_true(a["token"] != b["token"])
	assert_true(_core.record("anna").token_hash != a["token"], "nur der Hash")
	assert_false(JSON.stringify(_core.state_of("anna")).contains(_core.record("anna").token_hash))
	assert_false(GameMessage.decode(GameMessage.encode(a)).is_empty())


func test_name_needs_its_token() -> void:
	var token := str(_hello(_core)["token"])
	_core.leave("anna")
	for wrong: String in ["", "falsch", PlayerToken.digest(token)]:
		var reply := _hello(_core, wrong)
		assert_eq(reply.get("code", ""), ServerCore.ERR_TOKEN, wrong)
		assert_false(_core.record("anna").connected)
	var back := _hello(_core, token)
	assert_eq(back["typ"], "willkommen")
	assert_false(back.has("token"), "kein zweites Token")


func test_stranger_cannot_join_while_owner_plays() -> void:
	var token := str(_hello(_core)["token"])
	assert_eq(_hello(_core)["code"], ServerCore.ERR_TOKEN)
	assert_eq(_hello(_core, token)["code"], ServerCore.ERR_NAME_TAKEN)


func test_refused_join_issues_nothing() -> void:
	_core.max_guests = 0
	assert_eq(_hello(_core)["code"], ServerCore.ERR_FULL)
	assert_eq(_core.record("anna"), null)


func test_local_player_needs_no_token() -> void:
	var reply := _core.handle(GameMessage.hello(1, "lokal"))[0]
	assert_false(reply.has("token"))
	_core.leave("lokal")
	assert_eq(_core.handle(GameMessage.hello(2, "lokal"))[0]["typ"], "willkommen")


func test_token_survives_server_restart_as_hash() -> void:
	var token := str(_hello(_core)["token"])
	var text := JSON.stringify(WorldStore.capture(_core))
	assert_false(text.contains(token))
	var again := ServerCore.new()
	WorldStore.apply(again, JSON.parse_string(text))
	assert_eq(_hello(again)["code"], ServerCore.ERR_TOKEN)
	assert_eq(_hello(again, token)["typ"], "willkommen")


func test_names_without_token_go_to_the_next_comer() -> void:
	WorldStore.apply(_core, {"spieler": {"anna": {"token": "kaputt"}}})
	assert_true(_hello(_core).has("token"))


func test_client_stores_per_server_and_name() -> void:
	var home := TokenStore.server_key(" Haus.local ", 24560)
	assert_eq(home, "haus.local:24560")
	assert_eq(TokenStore.read(home, "anna"), "")
	assert_true(TokenStore.store(home, "anna", "a"))
	assert_true(TokenStore.store(home, "ben", "b"))
	assert_true(TokenStore.store("andere:1", "anna", "c"))
	assert_eq(TokenStore.read(home, "anna"), "a")
	assert_eq(TokenStore.read(home, "ben"), "b")
	assert_eq(TokenStore.read("andere:1", "anna"), "c")
	assert_eq(TokenStore.read("andere:2", "anna"), "")


func test_client_sends_and_reports_the_token() -> void:
	var frame: Array[int] = [1]
	var ends := LocalLink.pair(func() -> int: return frame[0])
	var client := GameClient.new()
	client.setup(ends[0], "anna", "Anna")
	var issued: Array[String] = []
	client.token_issued.connect(func(t: String) -> void: issued.append(t))
	var sent: Array[Dictionary] = []
	ends[1].message_received.connect(func(m: Dictionary) -> void: sent.append(m))
	client.token = "alt"
	client.join()
	var welcome := GameMessage.welcome(1, "anna", {})
	welcome["token"] = "neu"
	ends[1].send_request(welcome)
	frame[0] += 1
	ends[1].poll()
	client._process(0.0)
	assert_eq(sent[0]["token"], "alt")
	assert_eq(issued, ["neu"] as Array[String])
	client.free()
