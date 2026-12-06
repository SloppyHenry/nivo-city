extends "res://tests/test_case.gd"
## Account requests on the server: rate limit per IP across several connections, reply only after
## computing ([member AccountService.threaded]) and only to guests that are still connected.

const PW := "geheim-lang-123"

var _core: ServerCore
var _failed: Array[ServerPeer] = []
var _gone: Array[ServerPeer] = []
var _login: ServerLogin


func before_each() -> void:
	_core = ServerCore.new()
	_core.accounts = AccountService.new(AccountStore.new())
	_core.accounts.rounds = PasswordHash.MIN_ROUNDS
	_failed.clear()
	_gone.clear()
	var still := func(p: ServerPeer) -> bool: return not _gone.has(p)
	_login = ServerLogin.new(_core, func(p: ServerPeer) -> void: _failed.append(p), still)
	_login.now = func() -> float: return 1000.0


func _guest(ip: String) -> ServerPeer:
	var link := NetLink.new()
	link.remote_ip = ip
	return ServerPeer.new(link)


func test_ip_brake_spans_connections() -> void:
	_core.handle(AccountMessage.register(1, "Neo", "n@m.de", PW, false))
	_core.handle(AccountMessage.register(1, "Ida", "i@m.de", PW, false))
	for i: int in LoginBrake.FREE:  # a new connection per attempt, changing names
		var who := "neo" if i % 2 == 0 else "ida"
		_login.request(AccountMessage.login(2, who, "falsch-falsch", false), _guest("203.0.113.7"))
	assert_eq(_failed.size(), LoginBrake.FREE, "Alle Fehlversuche gezählt")
	assert_true(_login.ip_brake.wait("203.0.113.7", 1000.0) > 0.0, "IP gebremst")
	var peer := _guest("203.0.113.7")
	_login.request(AccountMessage.login(3, "ida", "falsch-falsch", false), peer)
	assert_eq(_failed.size(), LoginBrake.FREE, "Gebremst: Passwort gar nicht erst geprüft")
	_login.request(AccountMessage.login(4, "ida", "falsch-falsch", false), _guest("198.51.100.2"))
	assert_eq(_failed.size(), LoginBrake.FREE + 1, "Andere IP wird normal geprüft")


func test_no_answer_after_disconnect() -> void:
	var peer := _guest("192.0.2.1")
	_gone.append(peer)
	_login.request(AccountMessage.login(1, "niemand", "falsch-falsch", false), peer)
	assert_eq(_failed.size(), 0, "Getrennte Verbindung bekommt nichts mehr")


func test_threaded_login_answers_later() -> void:
	_core.handle(AccountMessage.register(1, "Neo", "n@m.de", PW, false))
	_core.accounts.threaded = true
	var got: Array[Dictionary] = []
	_core.accounts.login_async("neo", PW, false, func(r: Dictionary) -> void: got.append(r))
	assert_eq(got.size(), 0, "Im Hintergrund: Antwort erst im nächsten Frame")
