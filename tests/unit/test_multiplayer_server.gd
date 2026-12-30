extends "res://tests/test_case.gd"
## ServerCore and ServerHub with several players, via LocalLinks with their own frame counting.

var _frame: int = 1
var _core: ServerCore
var _hub: ServerHub
## Client ends per name and what arrived there.
var _links: Dictionary = {}
var _got: Dictionary = {}
var _left: Array[String] = []
var _tokens: Dictionary = {}


func before_each() -> void:
	_frame = 1
	_core = ServerCore.new()
	_core.allow_test_booking = true
	_core.map_info = {"name": "Neontal", "pruefsumme": "abc"}
	_hub = ServerHub.new(_core)
	_links = {}
	_got = {}
	_left = []
	_tokens = {}
	_hub.player_left.connect(func(id: String, _why: String) -> void: _left.append(id))


func _connect(key: String, local: bool = false) -> LocalLink:
	var ends := LocalLink.pair(func() -> int: return _frame)
	_links[key] = ends[0]
	_got[key] = []
	ends[0].message_received.connect(func(m: Dictionary) -> void: _got[key].append(m))
	if local:
		_hub.add_local(ends[1])
	else:
		_hub.add_guest(ends[1])
	return ends[0]


## One frame: server, then all clients.
func _step(delta: float = 0.0) -> void:
	_frame += 1
	_hub.tick(delta)
	for link: LocalLink in _links.values():
		link.poll()


## Trigger a broadcast and let it arrive.
func _settle() -> void:
	_step(0.2)
	_step()


func _send(key: String, msg: Dictionary) -> void:
	(_links[key] as LocalLink).send_request(msg)


func _join(name: String) -> String:
	var id := PlayerName.id_of(name)
	_connect(id)
	_send(id, GameMessage.hello(1, id, name, str(_tokens.get(id, ""))))
	_step()
	_step()
	for welcome: Dictionary in _of(id, "willkommen"):
		if welcome.has("token"):
			_tokens[id] = welcome["token"]
	return id


func _of(key: String, type: String) -> Array:
	return (_got[key] as Array).filter(func(m: Dictionary) -> bool: return m["typ"] == type)


func _walk(id: String, x: float) -> void:
	_send(id, GameMessage.movement(2, id, Vector2(x, 0.0), 0.0, PlayerModeSwitch.Mode.FUSS))
	_step()


func test_two_guests_join_with_own_state() -> void:
	var a := _join("Anna")
	var b := _join("Ben")
	var welcome: Dictionary = _of(a, "willkommen")[0]
	assert_eq(welcome["zustand"]["profil"]["name"], "Anna")
	assert_eq(welcome["karte"]["pruefsumme"], "abc")
	assert_eq(int(welcome["zustand"]["geld"]["bar"]), 200)
	assert_eq(_of(b, "willkommen").size(), 1)
	assert_eq(_core.connected_ids().size(), 2)


func test_money_belongs_to_one_player() -> void:
	_connect("lokal", true)
	_send("lokal", GameMessage.hello(1, "lokal"))
	var b := _join("Ben")
	_send("lokal", GameMessage.test_booking(2, "lokal"))
	_step()
	_step()
	assert_eq(_core.record("lokal").wallet.cash, 210)
	assert_eq(_core.record(b).wallet.cash, 200)
	assert_eq(_of("lokal", "geld_geaendert").size(), 1)
	assert_eq(_of(b, "geld_geaendert").size(), 0)


func test_positions_go_to_others_only() -> void:
	var a := _join("Anna")
	var b := _join("Ben")
	_walk(a, 3.0)
	_settle()
	var seen: Array = _of(b, "mitspieler")[-1]["liste"]
	assert_eq(seen.size(), 1)
	assert_eq(seen[0]["name"], "Anna")
	assert_almost_eq(float(seen[0]["x"]), 3.0)
	assert_eq(_of(a, "mitspieler").size(), 0)


func test_unknown_mode_is_invisible() -> void:
	_connect("lokal", true)
	_send("lokal", GameMessage.hello(1, "lokal"))
	var b := _join("Ben")
	_send("lokal", GameMessage.movement(2, "lokal", Vector2.ONE, 0.0, 0))
	_step()
	_settle()
	assert_eq(_of(b, "mitspieler").size(), 0)


func test_broadcast_is_at_most_ten_per_second() -> void:
	var a := _join("Anna")
	var b := _join("Ben")
	for i: int in 60:
		_walk(a, i * 0.01)
		_step(1.0 / 120.0)
	var count := _of(b, "mitspieler").size()
	assert_true(count >= 3 and count <= 6, "in 0,5 s: %d" % count)


func test_hub_leave_keeps_money_and_spot() -> void:
	var a := _join("Anna")
	var ends := LocalLink.pair(func() -> int: return _frame)
	_hub.add_guest(ends[1])
	ends[0].send_request(GameMessage.hello(1, "ben", "Ben"))
	_step()
	_walk(a, 3.0)
	ends[1].closed.emit("weg")
	assert_eq(_left, ["ben"] as Array[String])
	assert_eq(_core.record("ben").wallet.cash, 200)
	_hub.close_guests("Ende")
	assert_eq(_core.connected_ids().size(), 0)
	assert_true(_core.record(a).has_spot)


func test_silent_guest_times_out_local_player_stays() -> void:
	_connect("lokal", true)
	_send("lokal", GameMessage.hello(1, "lokal"))
	var a := _join("Anna")
	var b := _join("Ben")
	_walk(a, 3.0)
	_settle()
	for i: int in 22:
		_send(b, GameMessage.ping(i, b))
		_step(0.5)
	assert_eq(_left, [a] as Array[String])
	assert_eq(_core.connected_ids(), ["lokal", b] as Array[String])
	assert_eq(_of(b, "mitspieler")[-1]["liste"], [], "Figur verschwindet")
	assert_true(_of(b, "pong").size() > 0)


func test_rejoin_gets_money_and_spot() -> void:
	var a := _join("Anna")
	_core.record(a).wallet.book(10, Wallet.REASON_TEST, 0.0)
	_walk(a, 7.0)
	_step()
	for i: int in 12:
		_step(1.0)
	assert_eq(_core.connected_ids().size(), 0)
	_join("Anna")
	var welcome: Dictionary = _of(a, "willkommen")[-1]
	assert_eq(int(welcome["zustand"]["geld"]["bar"]), 210)
	assert_almost_eq(float(welcome["zustand"]["lage"]["x"]), 7.0)


func test_name_taken_wrong_and_full() -> void:
	_join("Anna")
	_connect("zweit")
	_send("zweit", GameMessage.hello(1, "anna", "ANNA", str(_tokens.get("anna", ""))))
	_connect("kurz")
	_send("kurz", GameMessage.hello(1, "ab", "ab"))
	_step()
	_step()
	assert_eq(_of("zweit", "fehler")[0]["code"], ServerCore.ERR_NAME_TAKEN)
	assert_eq(_of("kurz", "fehler")[0]["code"], ServerCore.ERR_NAME)
	_core.max_guests = 1
	_connect("ben")
	_send("ben", GameMessage.hello(1, "ben", "Ben"))
	_step()
	_step()
	assert_eq(_of("ben", "fehler")[0]["code"], ServerCore.ERR_FULL)
	assert_eq(_hub.players(), ["anna"] as Array[String])


func test_host_name_is_taken_too() -> void:
	_connect("lokal", true)
	_send("lokal", GameMessage.hello(1, "lokal", "Anna"))
	_step()
	_connect("anna")
	_send("anna", GameMessage.hello(1, "anna", "Anna"))
	_step()
	_step()
	assert_eq(_of("anna", "fehler")[0]["code"], ServerCore.ERR_NAME_TAKEN)


func test_guest_cannot_use_foreign_or_local_id() -> void:
	_connect("lokal", true)
	_send("lokal", GameMessage.hello(1, "lokal"))
	var a := _join("Anna")
	var b := _join("Ben")
	_send(a, GameMessage.test_booking(2, b))
	_send(a, GameMessage.test_booking(3, "lokal"))
	_connect("dieb")
	_send("dieb", GameMessage.hello(1, "lokal"))
	_send("dieb", GameMessage.test_booking(2, b))
	_step()
	_step()
	assert_eq(_core.record(b).wallet.cash, 200)
	assert_eq(_core.record("lokal").wallet.cash, 200)
	assert_eq(_of(a, "fehler").size(), 2)
	assert_eq(_of("dieb", "fehler").size(), 2)


func test_query_answers_without_joining() -> void:
	_join("Anna")
	_connect("frage")
	_send("frage", GameMessage.query(1, "anna"))
	_send("frage", GameMessage.query(2, "ben"))
	_step()
	_step()
	var replies := _of("frage", "auskunft_antwort")
	assert_true(str(replies[0]["grund"]).contains("schon in der Runde"))
	assert_eq(replies[1]["grund"], "")
	assert_eq(int(replies[1]["spieler"]), 1)
	assert_eq(_core.record("ben"), null)


func test_rate_limit_and_abuse() -> void:
	var a := _join("Anna")
	for i: int in 100:
		_send(a, GameMessage.ping(i, a))
	_step()
	_step()
	assert_eq(_of(a, "fehler").size(), 1, "nur eine Warnung")
	for i: int in 300:
		_send(a, GameMessage.ping(i, a))
	_step()
	assert_eq(_left, [a] as Array[String])


func test_connection_without_hello_is_dropped() -> void:
	_connect("stumm")
	for i: int in 7:
		_step(1.0)
	_send("stumm", GameMessage.hello(1, "stumm", "Stumm"))
	_step()
	assert_eq(_core.connected_ids().size(), 0)


func test_new_types_survive_json() -> void:
	var list := [{"id": "a", "name": "A", "x": 1.5, "z": 2.0, "yaw": 0.0, "modus": 1}]
	var query := GameMessage.query(1, "anna")
	for msg: Dictionary in [
		query,
		GameMessage.query_reply(query, {"name": "Neontal"}, 2, ""),
		GameMessage.ping(2, "anna"),
		GameMessage.pong(GameMessage.ping(2, "anna")),
		GameMessage.players("anna", list),
		GameMessage.hello(3, "anna", "Anna"),
	]:
		var back := GameMessage.decode(GameMessage.encode(msg))
		assert_eq(str(back.get("typ", "")), str(msg["typ"]))
		assert_eq(back.size(), msg.size())
	assert_eq(
		GameMessage.problem({"typ": "mitspieler", "spieler_id": "a", "liste": {}}) != "", true
	)


func test_spot_is_checked() -> void:
	assert_eq(ServerSections.spot({"x": 1, "z": 2, "yaw": 0, "modus": 9}), {})
	assert_eq(ServerSections.spot({"x": 1, "z": 2, "yaw": 0, "modus": 0})["modus"], 1)
	assert_eq(ServerSections.spot({"x": 1.0e9, "z": 2, "yaw": 0, "modus": 1}), {})
	assert_eq(ServerSections.spot({"x": 1, "z": 2, "yaw": 0, "modus": 1})["x"], 1.0)
	assert_eq(ServerSections.MAX_MODE, PlayerModeSwitch.Mode.BOOT)
