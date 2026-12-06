class_name JoinGate
extends RefCounted
## Join check via the admin service: a guest's `hallo` waits until the
## service confirms the session (it checks lock, ban, whitelist and confirmation). The gate
## remembers confirmed sessions so [RemoteAccounts] can answer synchronously.

## How long a `hallo` waits for the service.
const WAIT_SECONDS := 5.0
const NO_SERVICE := "Die Server-Verwaltung ist gerade nicht erreichbar. Bitte später erneut."

var link: ServiceLink
## Token → {konto, nick, stumm_bis}.
var confirmed: Dictionary[String, Dictionary] = {}
## Request no. → [callback, remaining time, token].
var _pending: Dictionary[int, Array] = {}
var _next: int = 1


func _init(p_link: ServiceLink) -> void:
	link = p_link
	link.message.connect(_on_message)


## true if the `hallo` [param msg] is already confirmed.
func passed(msg: Dictionary) -> bool:
	var entry: Dictionary = confirmed.get(str(msg.get("token", "")), {})
	return not entry.is_empty() and entry["konto"] == str(msg["spieler_id"])


## Asks the service; [param done] receives (ok: bool, grund: String).
func check(msg: Dictionary, done: Callable) -> void:
	var token := str(msg.get("token", ""))
	if (
		token.is_empty()
		or not link.send({"typ": "token_pruefen", "anfrage": _next, "token": token})
	):
		done.call(false, NO_SERVICE if not token.is_empty() else "Bitte neu anmelden")
		return
	_pending[_next] = [done, WAIT_SECONDS, token]
	_next += 1


## Time for the waiting requests.
func tick(delta: float) -> void:
	for id: int in _pending.keys():
		_pending[id][1] = float(_pending[id][1]) - delta
		if float(_pending[id][1]) <= 0.0:
			var done: Callable = _pending[id][0]
			_pending.erase(id)
			done.call(false, NO_SERVICE)


## Forgets an account's sessions (lock, kick).
func forget(account: String) -> void:
	for token: String in confirmed.keys():
		if confirmed[token]["konto"] == account:
			confirmed.erase(token)


func _on_message(msg: Dictionary) -> void:
	var id := int(msg.get("anfrage", 0))
	if not _pending.has(id) or not str(msg.get("typ", "")) in ["token_ok", "token_falsch"]:
		return
	var done: Callable = _pending[id][0]
	var token: String = _pending[id][2]
	_pending.erase(id)
	if msg["typ"] == "token_falsch":
		done.call(false, str(msg.get("grund", "")))
		return
	var entry := {
		"konto": str(msg["konto"]),
		"nick": str(msg["nick"]),
		"stumm_bis": float(msg.get("stumm_bis", 0))
	}
	confirmed[token] = entry
	done.call(true, "")
