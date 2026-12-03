extends Node
## Headless-Client für tools/server/g1e_e2e.sh: Auskunft (konten_url), Registrierung beim
## Verwaltungsdienst über [ServiceAccountClient], Beitritt mit dessen Sitzung, Chat, dann
## Warten auf den Rauswurf durch die Verwaltung. Ausgabe "E2E ok|FEHLER …".
##   godot --headless --path . --script tools/dev/abnahme/g1e_start.gd -- --port N --name Gina

const PW := "e2e-passwort-123"

var _args: Dictionary = {}
var _client: GameClient
var _gone := ""
var _chat: Array[String] = []
var _failed := 0


func _ready() -> void:
	var raw := OS.get_cmdline_user_args()
	for i: int in raw.size():
		if raw[i].begins_with("--"):
			_args[raw[i].substr(2)] = raw[i + 1] if i + 1 < raw.size() else ""
	_run()


func _run() -> void:
	var address := "127.0.0.1:%s" % str(_args.get("port", "24560"))
	var url := await _konten_url(address)
	_check("Auskunft nennt konten_url", not url.is_empty(), url)
	var account := await _register(url, str(_args.get("name", "Gina")))
	_check("Registrierung beim Dienst", account.has("sitzung"), str(account))
	if _failed == 0 and await _join(address, account):
		_client.send_chat("Hallo E2E")
		await _wait(5.0, func() -> bool: return "Hallo E2E" in _chat)
		_check("Chat kommt zurück", "Hallo E2E" in _chat, str(_chat))
		print("E2E BEREIT_FUER_RAUSWURF")
		await _wait(30.0, func() -> bool: return _gone != "")
		_check("Rauswurf trennt", _gone != "", _gone)
		print("E2E Grund: %s" % _gone)
	print("E2E ENDE Fehler: %d" % _failed)
	get_tree().quit(0 if _failed == 0 else 1)


func _konten_url(address: String) -> String:
	var ping := ServerPing.new()
	add_child(ping)
	var got: Array[String] = []
	ping.answered.connect(func(m: Dictionary) -> void: got.append(str(m.get("konten_url", ""))))
	ping.failed.connect(func() -> void: got.append(""))
	ping.ping(address)
	await _wait(10.0, func() -> bool: return not got.is_empty())
	return got[0] if not got.is_empty() else ""


func _register(url: String, name: String) -> Dictionary:
	var web := ServiceAccountClient.new()
	add_child(web)
	var got: Array[Dictionary] = []
	web.finished.connect(func(r: Dictionary) -> void: got.append(r))
	var refused := web.open(url)
	if not refused.is_empty():
		return {"text": refused}
	var email := "%s@e2e.test" % name.to_lower()
	web.send(AccountMessage.register(1, name, email, PW, false))
	await _wait(10.0, func() -> bool: return not got.is_empty())
	return got[0] if not got.is_empty() else {}


func _join(address: String, account: Dictionary) -> bool:
	_client = GameClient.new()
	_client.setup(NetLink.dial(address, 24560), str(account["konto"]), str(account["nick"]))
	_client.token = str(account["sitzung"])
	_client.map_checksum = SaveGame.map_checksum(MapSource.NEONTAL_DIR)
	_client.disconnected.connect(func(reason: String) -> void: _gone = reason)
	_client.chat_received.connect(func(_id: int, _n: String, t: String) -> void: _chat.append(t))
	get_tree().root.add_child(_client)
	await _wait(20.0, func() -> bool: return _client.state.welcomed or _gone != "")
	_check("Beitritt mit Sitzung des Dienstes (UUID)", _client.state.welcomed, _gone)
	_check("Konto-ID ist UUID", AccountStore.is_account_id(str(account["konto"])))
	return _client.state.welcomed


func _wait(seconds: float, done: Callable) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	return done.call()


func _check(what: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("E2E ok %s" % what)
	else:
		_failed += 1
		print("E2E FEHLER %s %s" % [what, detail])
