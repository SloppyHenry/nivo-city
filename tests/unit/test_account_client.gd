extends "res://tests/test_case.gd"
## Client-Seite der Konten (G1d.3): gemerkte Sitzungen, ws-Sperre, eingebauter Server,
## lokale Konten mit eigener Ablage und Übernahme der alten Stände.

const PW := "geheim-lang-123"
const ROOT := "user://test_konten_lokal"


func before_each() -> void:
	SessionStore.path = "user://test_sitzungen.json"
	DirAccess.remove_absolute(SessionStore.path)
	LocalAccounts.root = ROOT
	LocalAccounts.old_saves = "user://test_alt_spielstaende"
	LocalAccounts.old_avatar = "user://test_alt_avatar.json"


func after_each() -> void:
	DirAccess.remove_absolute(SessionStore.path)
	SessionStore.path = SessionStore.PATH
	LocalAccounts.deactivate()
	LocalAccounts.root = LocalAccounts.ROOT
	LocalAccounts.old_saves = SaveGame.ROOT
	LocalAccounts.old_avatar = AvatarStore.PATH


func test_session_store() -> void:
	var login := {"konto": "konto_1", "nick": "Neo", "sitzung": "abc", "ablauf": 2000}
	assert_true(SessionStore.store("haus:1", login))
	assert_eq(SessionStore.read("haus:1", 1000.0)["sitzung"], "abc")
	assert_eq(SessionStore.read("haus:1", 3000.0), {}, "Abgelaufen")
	assert_eq(SessionStore.read("anders:1", 1000.0), {})
	assert_false(FileAccess.get_file_as_string(SessionStore.path).contains(PW))
	assert_true(SessionStore.forget("haus:1"))
	assert_eq(SessionStore.read("haus:1", 1000.0), {}, "Vergessen")


func test_password_only_secure_or_local() -> void:
	assert_eq(
		AccountClient.insecure(ServerAddress.parse("ws://beispiel.de", 1)),
		AccountClient.INSECURE_TEXT
	)
	assert_eq(AccountClient.insecure(ServerAddress.parse("wss://beispiel.de", 1)), "")
	assert_eq(AccountClient.insecure(ServerAddress.parse("localhost", 1)), "")
	assert_eq(AccountClient.insecure(ServerAddress.parse("127.0.0.1", 1)), "")
	for home: String in [
		"192.168.178.21", "10.0.0.2", "172.20.1.1", "raspberrypi", "pi.local", "[fd00::1]"
	]:
		assert_eq(AccountClient.insecure(ServerAddress.parse(home, 1)), "", "Heimnetz: " + home)
	for far: String in [
		"8.8.8.8", "172.32.0.1", "192.169.0.1", "spiel.beispiel.de", "[2001:db8::1]"
	]:
		assert_eq(
			AccountClient.insecure(ServerAddress.parse(far, 1)), AccountClient.INSECURE_TEXT, far
		)
	var client := AccountClient.new()
	assert_eq(client.open_remote("beispiel.de", 24560), AccountClient.INSECURE_TEXT)
	client.free()


func test_local_register_and_login() -> void:
	var service := AccountService.new(AccountStore.new())
	service.rounds = PasswordHash.MIN_ROUNDS
	var first := _ask(service, AccountMessage.register(1, "Neo", "n@m.de", PW, true))
	assert_true(str(first.get("konto", "")).begins_with("konto_"), str(first))
	var wrong := _ask(service, AccountMessage.login(1, "neo", "falsch-falsch", false))
	assert_eq(wrong.get("feld"), "passwort")
	var again := _ask(service, AccountMessage.login(1, "NEO", PW, false))
	assert_eq(again.get("konto"), first["konto"])


func test_local_account_takes_over_old_saves() -> void:
	DirAccess.make_dir_recursive_absolute(LocalAccounts.old_saves.path_join("schnell"))
	var f := FileAccess.open(LocalAccounts.old_avatar, FileAccess.WRITE)
	f.store_string("{}")
	f.close()
	LocalAccounts.activate("konto_eins")
	var own := ROOT.path_join("konto_eins")
	assert_eq(SaveGame.root, own.path_join("spielstaende"))
	assert_eq(AvatarStore.path, own.path_join("avatar.json"))
	assert_true(DirAccess.dir_exists_absolute(own.path_join("spielstaende/schnell")), "Stände da")
	assert_true(FileAccess.file_exists(own.path_join("avatar.json")), "Figur da")
	DirAccess.make_dir_recursive_absolute(LocalAccounts.old_saves)
	LocalAccounts.activate("konto_zwei")
	assert_false(
		DirAccess.dir_exists_absolute(ROOT.path_join("konto_zwei/spielstaende")), "Nur einmal"
	)
	_clean(ROOT)
	_clean(LocalAccounts.old_saves)


func _ask(service: AccountService, msg: Dictionary) -> Dictionary:
	var client := AccountClient.new()
	var got: Array[Dictionary] = []
	client.finished.connect(func(r: Dictionary) -> void: got.append(r))
	client.open_local(service)
	client.send(msg)
	for i: int in 5:
		client._process(0.01)
	client.free()
	return got[0] if not got.is_empty() else {}


func _clean(dir: String) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_clean(dir.path_join(sub))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
