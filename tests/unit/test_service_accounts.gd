extends "res://tests/test_case.gd"
## Login in the game at the admin service (HTTP layer without a network).


func test_passwords_only_over_https_or_this_machine() -> void:
	assert_eq(ServiceAccountClient.insecure("https://spiel.example.org/konto"), "")
	assert_eq(ServiceAccountClient.insecure("http://127.0.0.1:24561/api/spiel"), "")
	assert_eq(ServiceAccountClient.insecure("http://localhost/api/spiel"), "")
	assert_eq(ServiceAccountClient.insecure("http://192.168.1.5:24561"), "", "Heimnetz")
	assert_false(ServiceAccountClient.insecure("http://8.8.8.8:24561").is_empty())
	assert_false(ServiceAccountClient.insecure("http://127.0.0.1.evil.org").is_empty())


func test_requests_map_to_api() -> void:
	var login := ServiceAccountClient.request_of(AccountMessage.login(1, "Anna", "pw", true))
	assert_eq(login[0], "anmelden")
	assert_eq(login[1], {"kennung": "Anna", "passwort": "pw", "bleiben": true})
	var msg := AccountMessage.register(1, "Anna", "a@b.de", "pw", false)
	msg["einladung"] = "abc"
	var reg := ServiceAccountClient.request_of(msg)
	assert_eq(reg[0], "registrieren")
	assert_eq(reg[1]["einladung"], "abc")


func test_results() -> void:
	var ok := ServiceAccountClient.result_of(200, '{"konto": "x", "nick": "Anna", "sitzung": "s"}')
	assert_eq(ok["konto"], "x")
	var bad := ServiceAccountClient.result_of(400, '{"feld": "passwort", "text": "falsch"}')
	assert_eq(bad, {"feld": "passwort", "text": "falsch"})
	assert_eq(ServiceAccountClient.result_of(0, "")["text"], ServiceAccountClient.SILENT_TEXT)


func test_login_screen_shows_service_fields() -> void:
	var screen := LoginScreen.service("https://x/api/spiel", "wss://x", 24560)
	screen.show_mode(false)
	assert_true(screen.forgot_button.visible)
	screen.show_mode(true)
	assert_true((screen.edits["einladung"] as LineEdit).get_parent().visible)
	screen.free()
	var plain := LoginScreen.remote("127.0.0.1", 24560)
	plain.show_mode(true)
	assert_false((plain.edits["einladung"] as LineEdit).get_parent().visible)
	plain.free()


func test_coordinator_calls() -> void:
	var to := "nivo://join/abc"
	var login := ServiceAccountClient.coordinator_call(
		"anmelden", {"kennung": "Anna", "passwort": "pw", "bleiben": true}, to
	)
	assert_eq(login[0], "konto/anmelden")
	assert_eq(login[1]["server"], to)
	assert_eq(login[1]["geraet"], CentralLogin.device_name(), "stay = log this device in")
	var once := ServiceAccountClient.coordinator_call(
		"anmelden", {"kennung": "Anna", "passwort": "pw", "bleiben": false}, to
	)
	assert_eq(once[1], {"name": "Anna", "passwort": "pw", "server": to})
	var reg := ServiceAccountClient.coordinator_call(
		"registrieren",
		{"nick": "Anna", "email": "a@b.de", "passwort": "pw", "datenschutz": true},
		to
	)
	assert_eq(reg[0], "konto/registrieren")
	assert_true(reg[1]["datenschutz"])
	assert_eq(reg[1]["server"], to)
	var neu := ServiceAccountClient.coordinator_call(
		"passwort_neu", {"kennung": "Anna", "code": "ABCD-EFGH", "passwort": "neu"}, to
	)
	assert_eq(
		neu, ["konto/zuruecksetzen", {"name": "Anna", "code": "ABCD-EFGH", "passwort": "neu"}]
	)
	var ok := ServiceAccountClient.coordinator_call(
		"bestaetigen", {"sitzung": "nova", "code": "ABCD-EFGH"}, to
	)
	assert_eq(ok, ["konto/bestaetigen", {"name": "nova", "code": "ABCD-EFGH"}])
	var again := ServiceAccountClient.coordinator_call("code_neu", {"sitzung": "nova"}, to)
	assert_eq(again, ["konto/bestaetigung_neu", {"name": "nova"}])
	var refused := ServiceAccountClient.result_of(403, '{"text": "x", "bestaetigen": true}')
	assert_true(refused["bestaetigen"], "the game opens the code input")


func test_login_of_token() -> void:
	var inhalt := Marshalls.utf8_to_base64('{"sub":7,"name":"nova","v":1,"exp":99,"aud":"x"}')
	inhalt = inhalt.replace("+", "-").replace("/", "_").trim_suffix("=").trim_suffix("=")
	var token := inhalt + ".signatur"
	var r := ServiceAccountClient.login_of_token(token)
	assert_eq(r["konto"], "k7")
	assert_eq(r["nick"], "nova")
	assert_eq(r["sitzung"], token)
	assert_eq(r["ablauf"], 99)
	assert_true(ServiceAccountClient.login_of_token("kaputt").has("feld"))


func test_central_login_store() -> void:
	var old := CentralLogin.path
	CentralLogin.path = "user://test_nivo_konto.json"
	CentralLogin.forget()
	assert_eq(CentralLogin.read(), {})
	CentralLogin.store("https://k.example/", "geheim", {"konto": "k7", "nick": "nova"})
	assert_eq(CentralLogin.read()["nick"], "nova")
	assert_eq(CentralLogin.read("https://k.example")["geraet"], "geheim")
	assert_eq(CentralLogin.read("https://anderer.example"), {}, "only for its coordinator")
	CentralLogin.forget()
	assert_eq(CentralLogin.read(), {})
	CentralLogin.path = old


func test_forget_central_sessions() -> void:
	var old := SessionStore.path
	SessionStore.path = "user://test_sitzungen_zentral.json"
	var login := {"konto": "k7", "nick": "nova", "sitzung": "t", "ablauf": 9999999999}
	SessionStore.store("a", login)
	SessionStore.store("b", {"konto": "anna", "nick": "Anna", "sitzung": "t", "ablauf": 9999999999})
	SessionStore.forget_central()
	assert_eq(SessionStore.read("a"), {})
	assert_eq(SessionStore.read("b")["nick"], "Anna", "local accounts stay")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SessionStore.path))
	SessionStore.path = old
