extends "res://tests/test_case.gd"
## Tests für den Konten-Kern (G1d.1): Hash, Regeln, Bremse, Sitzungen.

const PW := "geheim-lang-123"
const FAST := PasswordHash.MIN_ROUNDS

var _clock: float = 1000.0


func _service() -> AccountService:
	var s := AccountService.new(AccountStore.new())
	s.rounds = FAST
	s.now = func() -> float: return _clock
	return s


## PBKDF2-HMAC-SHA256 nach den Prüfvektoren aus RFC 7914.
func test_pbkdf2_vectors() -> void:
	var a := PasswordHash.derive("passwd", "salt".to_utf8_buffer(), 1).hex_encode()
	assert_eq(a.substr(0, 16), "55ac046e56e3089f", "Vektor 1 Runde")
	var b := PasswordHash.derive("password", "salt".to_utf8_buffer(), 4096).hex_encode()
	assert_eq(b.substr(0, 16), "c5e478d59288c841", "Vektor 4096 Runden")


func test_hash_verify_and_salt() -> void:
	var e1 := PasswordHash.create(PW, FAST)
	var e2 := PasswordHash.create(PW, FAST)
	assert_true(PasswordHash.verify(PW, e1), "Richtiges Passwort passt")
	assert_false(PasswordHash.verify(PW + "x", e1), "Falsches Passwort passt nicht")
	assert_true(e1["salz"] != e2["salz"], "Jedes Konto eigenes Salz")
	assert_false(JSON.stringify(e1).contains(PW), "Kein Klartext im Eintrag")


func test_rules() -> void:
	assert_eq(AccountRules.email_problem("a@b.de"), "", "Gültige E-Mail")
	assert_true(AccountRules.email_problem("a@b").length() > 0, "Ohne Endung ungültig")
	assert_true(AccountRules.email_problem("a b@c.de").length() > 0, "Leerzeichen ungültig")
	assert_true(AccountRules.password_problem("kurz12345").length() > 0, "9 Zeichen zu kurz")
	assert_eq(AccountRules.password_problem("lang123456"), "", "10 Zeichen reichen")
	var p := AccountRules.registration_problem("Max", "m@x.de", PW, PW + "!")
	assert_eq(str(p.get("feld")), "bestaetigung", "Bestätigung muss passen")
	assert_eq(str(AccountRules.registration_problem("x", "m@x.de", PW, PW).get("feld")), "nick")


func test_brake() -> void:
	var b := LoginBrake.new()
	for i: int in LoginBrake.FREE - 1:
		b.failed("k", 0.0)
	assert_eq(b.wait("k", 0.0), 0.0, "Unter der Schwelle frei")
	b.failed("k", 0.0)
	assert_eq(b.wait("k", 0.0), 1.0, "Ab 5 Fehlern 1 s")
	b.failed("k", 0.0)
	assert_eq(b.wait("k", 0.0), 2.0, "Dann verdoppelt")
	for i: int in 20:
		b.failed("k", 0.0)
	assert_eq(b.wait("k", 0.0), LoginBrake.MAX_WAIT, "Höchstens 15 min")
	b.succeeded("k")
	assert_eq(b.wait("k", 0.0), 0.0, "Erfolg löscht")


func test_register_and_login() -> void:
	var s := _service()
	var r := s.register("Neo", "Neo@Matrix.de", PW, true)
	assert_true(str(r.get("konto", "")).begins_with("konto_"), "Konto-ID")
	assert_eq(str(s.register("neo", "x@y.de", PW, false).get("feld")), "nick", "Nick eindeutig")
	assert_eq(str(s.register("Trin", "neo@matrix.DE", PW, false).get("feld")), "email")
	assert_eq(s.login("NEO@matrix.de", PW, false).get("konto"), r["konto"], "Per E-Mail")
	assert_eq(s.login("neo", PW, false).get("konto"), r["konto"], "Per Nick")
	assert_eq(str(s.login("neo", "falsch-falsch", false).get("feld")), "passwort")
	assert_eq(str(s.login("niemand", PW, false).get("text")), AccountService.WRONG)


func test_login_brake_per_account() -> void:
	var s := _service()
	s.register("Neo", "neo@m.de", PW, false)
	for i: int in LoginBrake.FREE:
		s.login("neo", "falsch-falsch", false)
	assert_false(s.login("neo", PW, false).has("konto"), "Gesperrt trotz richtigem Passwort")
	_clock += 2.0
	assert_true(s.login("neo", PW, false).has("konto"), "Nach Wartezeit wieder frei")


func test_session_expiry_and_revoke() -> void:
	var s := _service()
	var r := s.register("Neo", "neo@m.de", PW, false)
	assert_true(s.session_ok(r["konto"], r["sitzung"]), "Sitzung gültig")
	assert_false(s.session_ok("konto_0000", r["sitzung"]), "Fremde Konto-ID nicht")
	_clock += AccountService.SHORT_SECONDS + 1.0
	assert_false(s.session_ok(r["konto"], r["sitzung"]), "Nach 12 h abgelaufen")
	var long := s.login("neo", PW, true)
	_clock += AccountService.SHORT_SECONDS + 1.0
	assert_true(s.session_ok(long["konto"], long["sitzung"]), "Angemeldet bleiben hält länger")
	s.logout(long["sitzung"])
	assert_false(s.session_ok(long["konto"], long["sitzung"]), "Abmelden widerruft")


func test_store_file_without_plaintext() -> void:
	var file := "user://test_konten/konten.json"
	var store := AccountStore.open(file)
	store.accounts.clear()
	store.sessions.clear()
	var s := AccountService.new(store)
	s.rounds = FAST
	var r := s.register("Neo", "neo@m.de", PW, true)
	var text := FileAccess.get_file_as_string(file)
	assert_false(text.contains(PW), "Kein Passwort in der Datei")
	assert_false(text.contains(str(r["sitzung"])), "Kein Token im Klartext")
	var again := AccountStore.open(file)
	assert_true(again.session_valid(r["konto"], r["sitzung"], 0.0), "Nach Laden gültig")
	assert_eq(again.find("NEO").get("id"), r["konto"], "Konto wieder da")
