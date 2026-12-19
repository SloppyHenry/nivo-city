extends "res://tests/test_case.gd"
## Companion apps on the game server: no figure in the world, same events as the PC.

var _core: ServerCore
var _hub: ServerHub
var _desk: CompanionDesk
var _out: Array[Dictionary] = []
var _now: int = 1_800_000_000


func before_each() -> void:
	_out.clear()
	_now = 1_800_000_000
	_core = ServerCore.new()
	_core.wall_clock = func() -> int: return _now
	_hub = ServerHub.new(_core)
	_desk = CompanionDesk.new(_hub, func(m: Dictionary) -> void: _out.append(m))


## As it arrives from the coupling: numbers are floats.
func _from_service(msg: Dictionary) -> void:
	_desk.take(JSON.parse_string(JSON.stringify(msg)))


func _attach(connection: int = 1) -> void:
	_from_service(
		{"typ": "companion_an", "konto": "anna", "nick": "Anna", "verbindung": connection}
	)


func _ask(request: Dictionary, connection: int = 1) -> void:
	_from_service(
		{
			"typ": "companion_anfrage",
			"konto": "anna",
			"verbindung": connection,
			"nachricht": request
		}
	)


func _types() -> Array:
	return _out.map(func(m: Dictionary) -> String: return m["nachricht"]["typ"])


func test_attaching_gives_a_snapshot_without_joining() -> void:
	_attach(7)
	assert_eq(_types()[0], GameMessage.ZUSTAND)
	assert_eq(int(_out[0]["verbindung"]), 7)
	assert_false(_core.record("anna").connected)
	assert_eq(_core.record("anna").name, "Anna")
	assert_true(_core.connected_ids().is_empty())


func test_requests_reach_every_device_and_errors_only_the_sender() -> void:
	if not LifeRules.available():
		return
	_attach()
	_out.clear()
	_ask(LifeMessage.start_shift(3, "someone_else", "pommesbude"))
	assert_eq(_types(), [LifeMessage.LEBEN_GEAENDERT])
	assert_eq(int(_out[0]["verbindung"]), 0)
	assert_true(_core.record("anna").leben.has("schicht"))
	_ask(LifeMessage.start_shift(4, "anna", "pommesbude"), 2)
	assert_eq(str(_out[1]["nachricht"]["typ"]), GameMessage.FEHLER)
	assert_eq(int(_out[1]["verbindung"]), 2)
	_out.clear()
	_now += 480
	_desk.tick(1.0)
	assert_true(_types().has(GameMessage.GELD_GEAENDERT))


func test_the_pc_shift_shows_up_in_the_app() -> void:
	if not LifeRules.available():
		return
	var ends := LocalLink.pair(func() -> int: return Engine.get_process_frames() + 1000)
	_hub.add_local(ends[1])
	_attach()
	_out.clear()
	_hub._on_message(GameMessage.hello(1, "anna", "Anna"), _hub._peers[0])
	_hub._on_message(LifeMessage.start_shift(2, "anna", "pommesbude"), _hub._peers[0])
	assert_eq(_types(), [GameMessage.ZUSTAND, LifeMessage.LEBEN_GEAENDERT])


func test_game_requests_and_detached_accounts_are_ignored() -> void:
	_attach()
	_out.clear()
	_ask(GameMessage.test_booking(2, "anna"))
	assert_eq(_types(), [GameMessage.FEHLER])
	_from_service({"typ": "companion_ab", "konto": "anna"})
	_out.clear()
	_ask(LifeMessage.end_shift(3, "anna"))
	assert_true(_out.is_empty())
	assert_false(_desk.take({"typ": "stumm"}))


func test_the_app_status_reaches_the_world_and_ends_with_the_app() -> void:
	if not LifeRules.available():
		return
	_attach()
	_out.clear()
	_ask(LifeMessage.phone_status(2, "x", true))
	assert_true(_out.is_empty())
	_core.tick(0.1)
	assert_true(_core.phones.joined("k9").size() == 1)
	_from_service({"typ": "companion_ab", "konto": "anna"})
	_core.tick(0.1)
	assert_true(_core.phones.joined("k9").is_empty())


## Coordinator accounts are named `k<number>` and join with their nick.
func test_central_account_ids_join_under_their_nick() -> void:
	var joined := _core.handle(GameMessage.hello(1, "k7", "Anna"))[0]
	assert_eq(str(joined["typ"]), GameMessage.WILLKOMMEN)
	var other := _core.handle(GameMessage.hello(2, "kai", "Anna"))[0]
	assert_eq(str(other["typ"]), GameMessage.FEHLER)


func test_taxi_only_while_playing() -> void:
	_attach()
	_out.clear()
	_ask({"typ": MobilMessage.TAXI_ANGEBOT, "anfrage_id": 4, "x": 10.0, "z": 20.0})
	assert_eq(_types(), [GameMessage.FEHLER])
	assert_eq(_out[0]["nachricht"]["text"], CompanionDesk.OFFLINE_TAXI_TEXT)
	# In the world the request goes on to the counter (here without streets: refused there).
	_core.record("anna").connected = true
	_out.clear()
	_ask({"typ": MobilMessage.TAXI_ANGEBOT, "anfrage_id": 5, "x": 10.0, "z": 20.0})
	assert_true(_out[0]["nachricht"]["text"] != CompanionDesk.OFFLINE_TAXI_TEXT)


func test_items_and_home_reach_the_app() -> void:
	if not LifeRules.available() or not HomeRules.available():
		return
	_attach()
	_out.clear()
	_ask({"typ": HomeMessage.WOHNUNG_HOLEN, "anfrage_id": 6, "besitzer": ""})
	var home: Dictionary = _out[-1]["nachricht"]
	assert_eq(home["typ"], HomeMessage.WOHNUNG_STAND)
	assert_true(home["stand"].has("raum"), "enriched for the phone")
	assert_true(str(home["stand"]["moebel"][0].get("name", "")) != "")
	_out.clear()
	_ask(
		{
			"typ": LifeMessage.GEGENSTAND_AKTION,
			"anfrage_id": 7,
			"aktion": "verkaufen",
			"gegenstand": "pommes",
			"anzahl": 1,
		}
	)
	# Nothing to sell yet: the life rules answer, not the coupling.
	assert_eq(_types(), [GameMessage.FEHLER])
	assert_true(_out[0]["nachricht"]["text"] != "Anfrage unbrauchbar")


func test_furniture_requests_reach_only_the_asking_app() -> void:
	if not HomeRules.available():
		return
	_attach(1)
	_attach(2)
	for typ: String in [
		HomeMessage.MOEBEL_KATALOG_HOLEN, HomeMessage.WOHNUNGEN_HOLEN, HomeMessage.WOHNUNG_PRUEFEN
	]:
		_out.clear()
		var req := {"typ": typ, "anfrage_id": 5}
		if typ == HomeMessage.WOHNUNG_PRUEFEN:
			req["aktion"] = {"art": "setzen", "teil": "stuhl_holz", "x": -0.9, "z": 1.0}
		_ask(req, 2)
		assert_eq(_out.size(), 1, "%s: one answer" % typ)
		assert_eq(int(_out[0]["verbindung"]), 2, "%s: only to the asking app" % typ)
		assert_true(str(_out[0]["nachricht"]["typ"]) != GameMessage.FEHLER, "%s passes" % typ)
