class_name RemoteAccounts
extends AccountService
## Konten beim Verwaltungsdienst: Sitzungen gelten, wenn [JoinGate] sie bestätigt hat.
## Registrieren und Anmelden laufen über die Spiel-API des Dienstes (HTTPS), nicht hier.

const ELSEWHERE := "Dieser Server führt die Konten in seiner Verwaltung. Bitte die Anmeldemaske benutzen."

var gate: JoinGate


func _init(p_gate: JoinGate) -> void:
	super._init(AccountStore.new())
	gate = p_gate


func register(_nick: String, _email: String, _password: String, _stay: bool) -> Dictionary:
	return _error("kennung", ELSEWHERE)


func login(_login_name: String, _password: String, _stay: bool) -> Dictionary:
	return _error("kennung", ELSEWHERE)


func logout(_token: String) -> void:
	pass


func session_ok(account_id: String, token: String) -> bool:
	return gate.passed({"spieler_id": account_id, "token": token})


func nick_of(account_id: String) -> String:
	for entry: Dictionary in gate.confirmed.values():
		if entry["konto"] == account_id:
			return str(entry["nick"])
	return ""
