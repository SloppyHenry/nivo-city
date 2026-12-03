extends "res://tests/test_case.gd"
## G1e B2/C2: Anmeldung im Spiel beim Verwaltungsdienst (HTTP-Schicht ohne Netz).


func test_passwords_only_over_https_or_this_machine() -> void:
	assert_eq(ServiceAccountClient.insecure("https://spiel.example.org/konto"), "")
	assert_eq(ServiceAccountClient.insecure("http://127.0.0.1:24561/api/spiel"), "")
	assert_eq(ServiceAccountClient.insecure("http://localhost/api/spiel"), "")
	assert_false(ServiceAccountClient.insecure("http://192.168.1.5:24561").is_empty())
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
