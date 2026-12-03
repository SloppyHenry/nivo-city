class_name AccountStore
extends RefCounted
## Konten und Sitzungen eines Servers in einer JSON-Datei. Passwörter nur als
## [PasswordHash]-Eintrag, Sitzungs-Tokens nur als SHA-256.

const VERSION := 1
const MAX_BYTES := 32 * 1024 * 1024
const PREFIX := "konto_"
const MAX_SESSIONS := 10
## Konto-IDs aus dem Verwaltungsdienst (G1e) bzw. später vom Koordinator: UUID.
const UUID_PATTERN := "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"

## Dateipfad; "" = nur im Speicher (Tests).
var path: String = ""
## Konto-ID → {id, nick, email, bestaetigt, passwort, angelegt}.
var accounts: Dictionary = {}
## Token-Hash → {konto, ablauf, seit}.
var sessions: Dictionary = {}


static func open(file: String) -> AccountStore:
	var store := AccountStore.new()
	store.path = file
	var f := FileAccess.open(file, FileAccess.READ) if not file.is_empty() else null
	if f == null or f.get_length() > MAX_BYTES:
		return store
	var data: Variant = JSON.parse_string(f.get_as_text())
	if data is Dictionary and int(data.get("version", 0)) == VERSION:
		store._take(data)
	return store


## Konto zu Nick oder E-Mail; {} ohne Treffer.
func find(login: String) -> Dictionary:
	var key := AccountRules.key_of(login)
	for account: Dictionary in accounts.values():
		if AccountRules.key_of(account["nick"]) == key or account["email"] == key:
			return account
	return {}


func nick_taken(nick: String) -> bool:
	var key := AccountRules.key_of(nick)
	return accounts.values().any(
		func(a: Dictionary) -> bool: return AccountRules.key_of(a["nick"]) == key
	)


func email_taken(email: String) -> bool:
	var key := AccountRules.key_of(email)
	return accounts.values().any(func(a: Dictionary) -> bool: return a["email"] == key)


## Legt ein Konto an; liefert die neue ID.
func create(nick: String, email: String, password: Dictionary, now: float) -> String:
	var id := PREFIX + Crypto.new().generate_random_bytes(8).hex_encode()
	accounts[id] = {
		"id": id,
		"nick": nick.strip_edges(),
		"email": AccountRules.key_of(email),
		"bestaetigt": false,
		"passwort": password,
		"angelegt": int(now),
	}
	save()
	return id


## Neue Sitzung; liefert {sitzung, ablauf}.
func open_session(account_id: String, seconds: float, now: float) -> Dictionary:
	var token := Crypto.new().generate_random_bytes(32).hex_encode()
	sessions[token.sha256_text()] = {"konto": account_id, "ablauf": now + seconds, "seit": now}
	_limit(account_id, now)
	save()
	return {"sitzung": token, "ablauf": int(now + seconds)}


## true, wenn [param token] eine gültige Sitzung von [param account_id] ist.
func session_valid(account_id: String, token: String, now: float) -> bool:
	var entry: Dictionary = sessions.get(token.sha256_text(), {})
	return (
		not token.is_empty()
		and str(entry.get("konto", "")) == account_id
		and float(entry.get("ablauf", 0.0)) > now
		and accounts.has(account_id)
	)


func revoke(token: String) -> void:
	if sessions.erase(token.sha256_text()):
		save()


func save() -> bool:
	if path.is_empty():
		return true
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var data := {"version": VERSION, "konten": accounts, "sitzungen": sessions}
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null or not f.store_string(JSON.stringify(data, "\t")):
		return false
	f.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK


## Abgelaufene Sitzungen weg, je Konto höchstens [constant MAX_SESSIONS].
func _limit(account_id: String, now: float) -> void:
	var own: Array = []
	for hash: String in sessions.keys():
		var entry: Dictionary = sessions[hash]
		if float(entry["ablauf"]) <= now:
			sessions.erase(hash)
		elif entry["konto"] == account_id:
			own.append([float(entry["seit"]), hash])
	own.sort()
	while own.size() > MAX_SESSIONS:
		sessions.erase((own.pop_front() as Array)[1])


func _take(data: Dictionary) -> void:
	var raw: Variant = data.get("konten")
	for id: Variant in raw if raw is Dictionary else {}:
		var a: Variant = raw[id]
		if id is String and (id as String).begins_with(PREFIX) and _is_account(a):
			accounts[id] = a
	var open_raw: Variant = data.get("sitzungen")
	for hash: Variant in open_raw if open_raw is Dictionary else {}:
		var s: Variant = open_raw[hash]
		if s is Dictionary and accounts.has(str(s.get("konto"))):
			sessions[hash] = {
				"konto": str(s["konto"]),
				"ablauf": float(s.get("ablauf", 0)),
				"seit": float(s.get("seit", 0)),
			}


static func _is_account(a: Variant) -> bool:
	return (
		a is Dictionary
		and (a as Dictionary).get("nick") is String
		and (a as Dictionary).get("email") is String
		and PasswordHash.is_entry((a as Dictionary).get("passwort"))
	)


## true für Konto-IDs (G1d `konto_…` oder UUID), false für alte Namens-IDs.
static func is_account_id(id: String) -> bool:
	if id.begins_with(PREFIX):
		return true
	var re := RegEx.create_from_string(UUID_PATTERN)
	return re.search(id) != null
