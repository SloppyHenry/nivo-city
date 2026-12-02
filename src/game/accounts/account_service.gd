class_name AccountService
extends RefCounted
## Registrieren, Anmelden, Abmelden und Sitzungsprüfung eines Servers.
## Antworten: Erfolg {konto, nick, sitzung, ablauf}, Fehler {feld, text}.

const STAY_SECONDS := 30.0 * 24.0 * 3600.0
const SHORT_SECONDS := 12.0 * 3600.0
const WRONG := "Kennung oder Passwort stimmt nicht."

var store: AccountStore
var brake := LoginBrake.new()
## Zeitquelle in Unix-Sekunden; Tests setzen eine eigene.
var now: Callable = func() -> float: return Time.get_unix_time_from_system()
## Runden für neue Passwörter (Tests nehmen weniger).
var rounds: int = PasswordHash.ROUNDS


func _init(account_store: AccountStore) -> void:
	store = account_store


func register(nick: String, email: String, password: String, stay: bool) -> Dictionary:
	var problem := AccountRules.registration_problem(nick, email, password, password)
	if not problem.is_empty():
		return problem
	if store.nick_taken(nick) or store.find(nick).size() > 0:
		return _error("nick", "Dieser Nickname ist schon vergeben.")
	if store.email_taken(email):
		return _error("email", "Diese E-Mail-Adresse ist schon registriert.")
	var t: float = now.call()
	var id := store.create(nick, email, PasswordHash.create(password, rounds), t)
	return _session(id, stay, t)


func login(login_name: String, password: String, stay: bool) -> Dictionary:
	var t: float = now.call()
	var account := store.find(login_name)
	var key := str(account.get("id", "?" + AccountRules.key_of(login_name)))
	var wait := brake.wait(key, t)
	if wait > 0.0:
		return _error("passwort", "Zu viele Fehlversuche. Bitte %d s warten." % ceili(wait))
	if account.is_empty():
		PasswordHash.derive(password, PackedByteArray([0]), rounds)  # gleiche Zeit wie ein Treffer
	if account.is_empty() or not PasswordHash.verify(password, account["passwort"]):
		brake.failed(key, t)
		return _error("passwort", WRONG)
	brake.succeeded(key)
	return _session(key, stay, t)


func logout(token: String) -> void:
	store.revoke(token)


func session_ok(account_id: String, token: String) -> bool:
	return store.session_valid(account_id, token, now.call())


func nick_of(account_id: String) -> String:
	return str(store.accounts.get(account_id, {}).get("nick", ""))


func _session(id: String, stay: bool, t: float) -> Dictionary:
	var s := store.open_session(id, STAY_SECONDS if stay else SHORT_SECONDS, t)
	return {"konto": id, "nick": nick_of(id), "sitzung": s["sitzung"], "ablauf": s["ablauf"]}


static func _error(field: String, text: String) -> Dictionary:
	return {"feld": field, "text": text}
