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
## true: Passwörter im WorkerThreadPool rechnen, Ergebnis kommt im nächsten Frame
## (dedizierter Server). false: sofort (Tests, Einzelspieler).
var threaded: bool = false


func _init(account_store: AccountStore) -> void:
	store = account_store


func register(nick: String, email: String, password: String, stay: bool) -> Dictionary:
	var out := {}
	register_async(nick, email, password, stay, func(r: Dictionary) -> void: out.merge(r))
	return out


func login(login_name: String, password: String, stay: bool) -> Dictionary:
	var out := {}
	login_async(login_name, password, stay, func(r: Dictionary) -> void: out.merge(r))
	return out


## Wie [method register]; [param done] bekommt die Antwort (mit [member threaded] später).
func register_async(
	nick: String, email: String, password: String, stay: bool, done: Callable
) -> void:
	var problem := _register_problem(nick, email, password)
	if not problem.is_empty():
		done.call(problem)
		return
	var work := func() -> Dictionary: return PasswordHash.create(password, rounds)
	_run(work, _finish_register.bind(nick, email, stay, done))


## Wie [method login]; [param done] bekommt die Antwort (mit [member threaded] später).
func login_async(login_name: String, password: String, stay: bool, done: Callable) -> void:
	var t: float = now.call()
	var account := store.find(login_name)
	var key := str(account.get("id", "?" + AccountRules.key_of(login_name)))
	var wait := brake.wait(key, t)
	if wait > 0.0:
		done.call(_error("passwort", "Zu viele Fehlversuche. Bitte %d s warten." % ceili(wait)))
		return
	var entry: Dictionary = (account.get("passwort", {}) as Dictionary).duplicate()
	var r := rounds
	var work := func() -> bool:
		if entry.is_empty():
			PasswordHash.derive(password, PackedByteArray([0]), r)  # gleiche Zeit wie ein Treffer
			return false
		return PasswordHash.verify(password, entry)
	_run(work, _finish_login.bind(key, stay, t, done))


## Rechnet [param work] (ohne Zugriff auf Zustand) und ruft [param then] mit dem Ergebnis
## im Hauptthread auf.
func _run(work: Callable, then: Callable) -> void:
	if not threaded:
		then.call(work.call())
		return
	WorkerThreadPool.add_task(func() -> void: then.call_deferred(work.call()))


func _register_problem(nick: String, email: String, password: String) -> Dictionary:
	var problem := AccountRules.registration_problem(nick, email, password, password)
	return problem if not problem.is_empty() else _taken(nick, email)


func _taken(nick: String, email: String) -> Dictionary:
	if store.nick_taken(nick) or store.find(nick).size() > 0:
		return _error("nick", "Dieser Nickname ist schon vergeben.")
	if store.email_taken(email):
		return _error("email", "Diese E-Mail-Adresse ist schon registriert.")
	return {}


func _finish_register(
	entry: Dictionary, nick: String, email: String, stay: bool, done: Callable
) -> void:
	# Während des Rechnens kann jemand anderes den Namen genommen haben.
	var problem := _taken(nick, email)
	if not problem.is_empty():
		done.call(problem)
		return
	var t: float = now.call()
	done.call(_session(store.create(nick, email, entry, t), stay, t))


func _finish_login(ok: bool, key: String, stay: bool, t: float, done: Callable) -> void:
	if not ok:
		brake.failed(key, t)
		done.call(_error("passwort", WRONG))
		return
	brake.succeeded(key)
	done.call(_session(key, stay, t))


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
