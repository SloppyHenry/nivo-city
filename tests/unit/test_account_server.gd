extends "res://tests/test_case.gd"
## Accounts on the server: requests before the `hallo`, session in the `hallo`, rate limit per
## connection, takeover of old players without an account.

const PW := "geheim-lang-123"

var _frame: int = 1
var _core: ServerCore
var _hub: ServerHub


func before_each() -> void:
	_frame = 1
	_core = ServerCore.new()
	_core.accounts = AccountService.new(AccountStore.new())
	_core.accounts.rounds = PasswordHash.MIN_ROUNDS
	_hub = ServerHub.new(_core)


func _register(nick: String, email: String, key := "") -> Dictionary:
	return _core.handle(AccountMessage.register(1, nick, email, PW, false, key))[0]


func test_messages_round_trip() -> void:
	for msg: Dictionary in [
		AccountMessage.register(3, "Neo", "n@m.de", PW, true, "alt"),
		AccountMessage.login(4, "neo", PW, false),
		AccountMessage.logout(5, "abc"),
	]:
		assert_eq(GameMessage.decode(GameMessage.encode(msg)), msg, str(msg["typ"]))


func test_register_then_hello_with_session() -> void:
	var r := _register("Neo", "n@m.de")
	assert_eq(r["typ"], AccountMessage.ANGEMELDET)
	assert_false(GameMessage.decode(GameMessage.encode(r)).is_empty(), "Antwort gültig")
	var id := str(r["konto"])
	var bad := _core.handle(GameMessage.hello(1, id, "Egal", "falsch"))[0]
	assert_eq(bad["code"], ServerCore.ERR_TOKEN, "Ohne gültige Sitzung kein Beitritt")
	var ok := _core.handle(GameMessage.hello(1, id, "Egal", str(r["sitzung"])))[0]
	assert_eq(ok["typ"], GameMessage.WILLKOMMEN)
	assert_eq(_core.record(id).name, "Neo", "Name kommt vom Konto")
	assert_false(ok.has("token"), "Kein G1c-Token mehr")


func test_field_errors_and_login() -> void:
	_register("Neo", "n@m.de")
	var twice := _register("NEO", "x@m.de")
	assert_eq(twice["feld"], "nick")
	assert_false(GameMessage.decode(GameMessage.encode(twice)).is_empty(), "Fehler mit feld gültig")
	var wrong := _core.handle(AccountMessage.login(2, "n@m.de", "falsch-falsch", false))[0]
	assert_eq(wrong["feld"], "passwort")
	var good := _core.handle(AccountMessage.login(2, "N@M.DE", PW, true))[0]
	assert_eq(good["typ"], AccountMessage.ANGEMELDET)
	var out := _core.handle(AccountMessage.logout(3, str(good["sitzung"])))[0]
	assert_eq(out["typ"], AccountMessage.ABGEMELDET)
	assert_false(_core.accounts.session_ok(str(good["konto"]), str(good["sitzung"])), "Widerrufen")


func test_no_accounts_server_refuses_account_requests() -> void:
	_core.accounts = null
	assert_eq(_register("Neo", "n@m.de")["code"], AccountMessage.ERR_ACCOUNT)


func test_connection_brake() -> void:
	_register("Neo", "n@m.de")
	var ends := LocalLink.pair(func() -> int: return _frame)
	var got: Array[Dictionary] = []
	ends[0].message_received.connect(func(m: Dictionary) -> void: got.append(m))
	_hub.add_guest(ends[1])
	for i: int in ServerHub.MAX_LOGIN_FAILS + 1:
		ends[0].send_request(AccountMessage.login(i, "neo", "falsch-falsch", false))
		ends[0].send_request(AccountMessage.login(i, "neo", "falsch-falsch", false))
		_frame += 1
		_hub.tick(ServerHub.LOGIN_PAUSE + 0.01)
		ends[0].poll()
	var waits := got.filter(
		func(m: Dictionary) -> bool: return m.get("code") == ServerCore.ERR_RATE
	)
	assert_true(waits.size() > 0, "Sofortiger zweiter Versuch muss warten")
	assert_true(_hub._peers.is_empty(), "Nach 10 Fehlern getrennt")


func test_legacy_player_moves_into_account() -> void:
	var token := PlayerToken.create()
	WorldStore.apply(_core, {"spieler": {"neo": {"token": PlayerToken.digest(token)}}})
	var old := _core.record("neo")
	assert_true(old != null, "Alter Spieler geladen")
	var money: Dictionary = old.wallet.to_dict()
	assert_eq(_register("Neo", "n@m.de")["feld"], "nick", "Ohne alten Schlüssel gesperrt")
	assert_eq(_register("Neo", "n@m.de", "falsch")["feld"], "nick", "Falscher Schlüssel")
	var r := _register("Neo", "n@m.de", token)
	var id := str(r["konto"])
	assert_eq(_core.record("neo"), null, "Alte ID frei")
	assert_eq(_core.record(id).wallet.to_dict(), money, "Geld übernommen")
	assert_eq(_core.record(id).token_hash, "")


func test_legacy_player_without_token_goes_to_first() -> void:
	WorldStore.apply(_core, {"spieler": {"neo": {}}})
	var r := _register("Neo", "n@m.de")
	assert_true(_core.record(str(r["konto"])) != null, "Übernommen")
