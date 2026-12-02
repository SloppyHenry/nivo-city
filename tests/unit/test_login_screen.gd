extends "res://tests/test_case.gd"
## Anmeldemaske (G1d.4): Umschalten, Fehler direkt am Feld, Registrieren am eingebauten
## Server mit „Angemeldet bleiben“.

const PW := "geheim-lang-123"
const ROOT := "user://test_login_konten"


func before_each() -> void:
	SessionStore.path = "user://test_login_sitzungen.json"
	DirAccess.remove_absolute(SessionStore.path)


func after_each() -> void:
	DirAccess.remove_absolute(SessionStore.path)
	SessionStore.path = SessionStore.PATH


func _screen() -> LoginScreen:
	var screen := LoginScreen.new()
	var service := AccountService.new(AccountStore.new())
	service.rounds = PasswordHash.MIN_ROUNDS
	screen._service = service
	(Engine.get_main_loop() as SceneTree).root.add_child(screen)
	return screen


func _type(screen: LoginScreen, key: String, text: String) -> void:
	(screen.edits[key] as LineEdit).text = text


func test_modes_show_their_fields() -> void:
	var screen := _screen()
	assert_true((screen.edits["kennung"] as LineEdit).get_parent().visible, "Anmelden: Kennung")
	assert_false((screen.edits["email"] as LineEdit).get_parent().visible)
	screen.show_mode(true)
	assert_false((screen.edits["kennung"] as LineEdit).get_parent().visible)
	for key: String in ["nick", "email", "passwort", "bestaetigung"]:
		assert_true((screen.edits[key] as LineEdit).get_parent().visible, key)
	assert_true((screen.edits["passwort"] as LineEdit).secret, "Passwort verdeckt")
	screen.free()


func test_errors_stand_at_the_field() -> void:
	var screen := _screen()
	screen.show_mode(true)
	_type(screen, "nick", "Neo")
	_type(screen, "email", "neo@m.de")
	_type(screen, "passwort", PW)
	_type(screen, "bestaetigung", PW + "x")
	screen._on_submit()
	assert_true((screen.errors["bestaetigung"] as Label).visible, "Fehler an der Bestätigung")
	assert_eq(screen._client, null, "Nichts gesendet")
	screen.free()


func test_register_signs_in_and_remembers() -> void:
	var screen := _screen()
	var got: Array[Dictionary] = []
	screen.signed_in.connect(func(l: Dictionary) -> void: got.append(l))
	screen.show_mode(true)
	_type(screen, "nick", "Neo")
	_type(screen, "email", "neo@m.de")
	_type(screen, "passwort", PW)
	_type(screen, "bestaetigung", PW)
	screen._on_submit()
	for i: int in 5:
		if screen._client != null:
			screen._client._process(0.01)
	assert_eq(got.size(), 1, "Angemeldet")
	assert_eq(SessionStore.read(SessionStore.LOCAL)["konto"], got[0]["konto"], "Gemerkt")
	assert_eq((screen.edits["passwort"] as LineEdit).text, "", "Passwort geleert")
	screen.free()


func test_remote_ws_warns_before_sending() -> void:
	var screen := LoginScreen.remote("beispiel.de", 24560)
	(Engine.get_main_loop() as SceneTree).root.add_child(screen)
	screen._ready()
	assert_eq(screen.status.text, AccountClient.INSECURE_TEXT)
	_type(screen, "kennung", "neo")
	_type(screen, "passwort", PW)
	screen._on_submit()
	assert_eq(screen.status.text, AccountClient.INSECURE_TEXT, "Kein Passwort über ws")
	screen.free()
