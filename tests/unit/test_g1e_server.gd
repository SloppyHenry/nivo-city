extends "res://tests/test_case.gd"
## Server-Verwaltung am Spielserver (G1e): Chat, Beitrittstor über den Dienst,
## Beitrittspasswort, Rauswurf, Einstellungsdatei.


class FakeLink:
	extends ServiceLink
	var sent: Array[Dictionary] = []
	var up := true

	func _init() -> void:
		super._init("ws://127.0.0.1:1", "x")

	func send(msg: Dictionary) -> bool:
		if up:
			sent.append(msg)
		return up


var _frame: int = 1
var _core: ServerCore
var _hub: ServerHub
var _link: FakeLink


func before_each() -> void:
	_frame = 1
	_core = ServerCore.new()
	_hub = ServerHub.new(_core)
	_link = FakeLink.new()
	_hub.gate = JoinGate.new(_link)
	_core.accounts = RemoteAccounts.new(_hub.gate)


## Gast verbinden; liefert [Client-Ende, empfangene Nachrichten].
func _guest() -> Array:
	var ends := LocalLink.pair(func() -> int: return _frame)
	var got: Array[Dictionary] = []
	ends[0].message_received.connect(func(m: Dictionary) -> void: got.append(m))
	_hub.add_guest(ends[1])
	return [ends[0], got]


func _step(client: GameLink) -> void:
	for i: int in 2:
		_frame += 1
		_hub.tick(0.05)
		client.poll()


## Letzte Nachricht vom Typ [param type] (oder irgendeine, wenn leer).
func _last(got: Array, type: String = "") -> Dictionary:
	for i: int in range(got.size() - 1, -1, -1):
		if type.is_empty() or got[i]["typ"] == type:
			return got[i]
	return {}


func _confirm(account: String, nick: String) -> void:
	var ask: Dictionary = _link.sent.back()
	assert_eq(ask["typ"], "token_pruefen")
	_link.message.emit(
		{"typ": "token_ok", "anfrage": ask["anfrage"], "konto": account, "nick": nick}
	)


func _join(account: String, nick: String) -> Array:
	var g := _guest()
	(g[0] as GameLink).send_request(GameMessage.hello(1, account, "", "tok_" + account))
	_step(g[0])
	_confirm(account, nick)
	_step(g[0])
	return g


func test_hallo_wartet_auf_den_dienst() -> void:
	var g := _join("konto_aa", "Anna")
	assert_false(_last(g[1], GameMessage.WILLKOMMEN).is_empty())
	assert_eq(_core.record("konto_aa").name, "Anna", "Nick vom Dienst")
	assert_eq(_hub.players(), ["konto_aa"] as Array[String])


func test_dienst_lehnt_ab_und_dienst_fehlt() -> void:
	var g := _guest()
	(g[0] as GameLink).send_request(GameMessage.hello(1, "konto_bb", "", "tok"))
	_step(g[0])
	_link.message.emit(
		{"typ": "token_falsch", "anfrage": _link.sent.back()["anfrage"], "grund": "Gebannt"}
	)
	_step(g[0])
	assert_eq(_last(g[1], GameMessage.FEHLER).get("text"), "Gebannt")
	assert_true(_hub.players().is_empty())
	_link.up = false
	var h := _guest()
	(h[0] as GameLink).send_request(GameMessage.hello(1, "konto_cc", "", "tok"))
	_step(h[0])
	assert_eq(_last(h[1], GameMessage.FEHLER).get("text"), JoinGate.NO_SERVICE)


func test_beitrittspasswort() -> void:
	_hub.join_password = "geheim"
	var g := _guest()
	(g[0] as GameLink).send_request(GameMessage.hello(1, "konto_aa", "", "tok"))
	_step(g[0])
	assert_eq(_last(g[1], GameMessage.FEHLER).get("text"), "Falsches Beitrittspasswort")
	var h := _guest()
	var hello := GameMessage.hello(1, "konto_aa", "", "tok_konto_aa")
	hello["server_passwort"] = "geheim"
	(h[0] as GameLink).send_request(hello)
	_step(h[0])
	assert_eq(_link.sent.back()["typ"], "token_pruefen", "Mit Passwort weiter zum Dienst")


func test_chat_verteilen_stumm_und_rauswurf() -> void:
	var a := _join("konto_aa", "Anna")
	var b := _join("konto_bb", "Ben")
	var said: Array = []
	_hub.chat.said.connect(
		func(id: int, p: String, n: String, t: String) -> void: said.append([p, t])
	)
	(a[0] as GameLink).send_request(ChatMessage.send(5, "konto_aa", "Hallo\u0007 Stadt"))
	_step(a[0])
	b[0].poll()
	var line := _last(b[1], ChatMessage.CHAT)
	assert_eq([line.get("name"), line.get("text")], ["Anna", "Hallo Stadt"])
	assert_eq(said, [["konto_aa", "Hallo Stadt"]])
	_hub.chat.muted["konto_aa"] = Time.get_unix_time_from_system() + 60.0
	(a[0] as GameLink).send_request(ChatMessage.send(6, "konto_aa", "Noch was"))
	_step(a[0])
	assert_eq(_last(a[1], GameMessage.FEHLER).get("code"), ChatRelay.ERR_CHAT)
	assert_true(_hub.kick("konto_bb", "Raus"))
	assert_eq(_hub.players(), ["konto_aa"] as Array[String])


func test_chat_rate_und_aus() -> void:
	var relay := ChatRelay.new()
	var online: Array[String] = ["x", "y"]
	for i: int in ChatRelay.PER_WINDOW:
		assert_eq(relay.take(ChatMessage.send(i, "x", "hi"), "x", "X", online).size(), 2)
	assert_eq(
		relay.take(ChatMessage.send(9, "x", "hi"), "x", "X", online)[0]["typ"], GameMessage.FEHLER
	)
	relay.enabled = false
	assert_eq(
		relay.take(ChatMessage.send(9, "y", "hi"), "y", "Y", online)[0]["typ"], GameMessage.FEHLER
	)
	assert_eq(ChatMessage.clean("  a\nb  ".repeat(100)).length(), ChatMessage.MAX_TEXT)
	for msg: Dictionary in [ChatMessage.send(1, "x", "t"), ChatMessage.line("x", 2, "", "S", "t")]:
		assert_eq(GameMessage.decode(GameMessage.encode(msg)), msg)


func test_einstellungsdatei_und_auskunft() -> void:
	var args := ServerArgs.parse(
		PackedStringArray(["--server", "--port", "25001", "--dienst", "ws://127.0.0.1:24562"])
	)
	ServerSettingsFile.apply_start({"port": 26000, "max_spieler": 8, "karte": "testtal"}, args)
	assert_eq(
		[args.port, args.max_guests, args.map_id, args.world], [25001, 8, "testtal", "testtal"]
	)
	var host := GameHost.new()
	ServerSettingsFile.apply_live(
		{"max_spieler": 3, "beitritt_passwort": "pw", "name": "Nacht", "chat": false}, host
	)
	assert_eq(host.server_core().max_guests, 3)
	assert_false(host.server_hub().chat.enabled)
	var reply := GameMessage.query_reply({"anfrage_id": 1, "spieler_id": "gast"}, {}, 0, "")
	reply.merge(host.server_hub().info_extra)
	assert_false(
		GameMessage.decode(GameMessage.encode(reply)).is_empty(), "Auskunft mit Zusatz gültig"
	)
	assert_eq(reply["passwort"], 1)
	host.free()


func test_uuid_counts_as_account_id() -> void:
	assert_true(AccountStore.is_account_id("konto_00aa"))
	assert_true(AccountStore.is_account_id("0f8e2c1a-1b2c-4d3e-8f90-0123456789ab"))
	assert_false(AccountStore.is_account_id("anna"))


func test_uuid_fits_player_id() -> void:
	assert_true(ServerCore.MAX_ID_LENGTH >= "0f8e2c1a-1b2c-4d3e-8f90-0123456789ab".length())


func test_server_args_fps() -> void:
	assert_eq(ServerArgs.parse(PackedStringArray(["--server"])).fps, ServerArgs.DEFAULT_FPS)
	assert_eq(ServerArgs.parse(PackedStringArray(["--server", "--fps", "30"])).fps, 30)
	assert_false(ServerArgs.parse(PackedStringArray(["--server", "--fps", "5"])).error.is_empty())
	assert_false(ServerArgs.parse(PackedStringArray(["--server", "--fps", "x"])).error.is_empty())
