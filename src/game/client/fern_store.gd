class_name FernStore
extends RefCounted
## Known servers without port forwarding in `user://fern_server.json`: which code belongs to
## which full ID ("My servers" per ID) and the access token per ID. From the
## second visit on, the stored ID is dialed directly, so a redirected code can't
## lead to someone else's server. Passwords are kept in memory only.

const PATH := "user://fern_server.json"
const MAX_BYTES := 256 * 1024
const MAX_SERVERS := 200

static var path: String = PATH
## Entered server password per input (only until the program ends).
static var _passwords: Dictionary = {}
## Last rejection per input: {grund, text}.
static var _denied: Dictionary = {}


## What gets dialed: the stored ID for a known code, otherwise the input.
static func target(text: String) -> String:
	var key := FernAddress.normalize(text)
	var known: Variant = _all().get("codes", {}).get(key)
	return known if known is String and FernAddress.is_fern(known) else key


static func token(id: String) -> String:
	var entry: Variant = _all().get("server", {}).get(id)
	return str((entry as Dictionary).get("token", "")) if entry is Dictionary else ""


## Remembers a server after successful access (code → ID, name, token).
static func remember(text: String, id: String, server_name: String, new_token: String) -> bool:
	if not FernAddress.is_fern(id):
		return false
	var all := _all()
	var codes: Dictionary = all.get("codes", {})
	var servers: Dictionary = all.get("server", {})
	var key := FernAddress.normalize(text)
	if FernAddress.is_code(key):
		codes[key] = id
	var entry: Dictionary = servers.get(id, {}) if servers.get(id) is Dictionary else {}
	if not server_name.is_empty():
		entry["name"] = server_name.left(40)
	if not new_token.is_empty():
		entry["token"] = new_token
	entry["zuletzt"] = int(Time.get_unix_time_from_system())
	servers.erase(id)
	servers[id] = entry
	if servers.size() > MAX_SERVERS:
		servers.erase(servers.keys()[0])
	all["codes"] = codes
	all["server"] = servers
	return _write(all)


## „Meine Server“, zuletzt besuchte zuerst: [{id, name, code, token (bool), zuletzt}].
static func servers() -> Array[Dictionary]:
	var all := _all()
	var codes: Dictionary = all.get("codes", {}) if all.get("codes") is Dictionary else {}
	var by_id := {}
	for code: Variant in codes:
		by_id[codes[code]] = str(code)
	var out: Array[Dictionary] = []
	var stored: Dictionary = all.get("server", {}) if all.get("server") is Dictionary else {}
	for id: Variant in stored:
		var entry: Variant = stored[id]
		if not FernAddress.is_fern(str(id)) or not entry is Dictionary:
			continue
		var e := entry as Dictionary
		(
			out
			. append(
				{
					"id": str(id),
					"name": str(e.get("name", "")),
					"code": str(by_id.get(id, "")),
					"token": not str(e.get("token", "")).is_empty(),
					"zuletzt": int(e.get("zuletzt", 0)),
				}
			)
		)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["zuletzt"] > b["zuletzt"])
	return out


## Admin service of server [param id] ("" = this machine) for "Veröffentlichen": {url, name}.
## Never a password: that is asked each time and kept in memory only.
static func admin_of(id: String) -> Dictionary:
	var known: Variant = _all().get("verwaltung", {})
	var entry: Variant = (known as Dictionary).get(_admin_key(id)) if known is Dictionary else null
	return entry if entry is Dictionary else {}


static func remember_admin(id: String, url: String, admin_name: String) -> bool:
	var all := _all()
	var known: Dictionary = all.get("verwaltung", {}) if all.get("verwaltung") is Dictionary else {}
	known[_admin_key(id)] = {"url": url.strip_edges().left(200), "name": admin_name.left(40)}
	all["verwaltung"] = known
	return _write(all)


static func _admin_key(id: String) -> String:
	return "lokal" if id.is_empty() else id


## Forgets a server completely (entry, token and codes pointing to it).
static func forget(id: String) -> bool:
	var all := _all()
	var servers_now: Dictionary = all.get("server", {}) if all.get("server") is Dictionary else {}
	var codes: Dictionary = all.get("codes", {}) if all.get("codes") is Dictionary else {}
	if not servers_now.erase(id):
		return false
	for code: Variant in codes.keys():
		if codes[code] == id:
			codes.erase(code)
	all["server"] = servers_now
	all["codes"] = codes
	if all.get("verwaltung") is Dictionary:
		(all["verwaltung"] as Dictionary).erase(id)
	return _write(all)


static func forget_token(id: String) -> void:
	var all := _all()
	var entry: Variant = all.get("server", {}).get(id)
	if entry is Dictionary:
		(entry as Dictionary).erase("token")
		_write(all)


static func set_password(text: String, password: String) -> void:
	_passwords[FernAddress.normalize(text)] = password


static func password(text: String) -> String:
	return str(_passwords.get(FernAddress.normalize(text), ""))


static func note_denied(text: String, reason: String, message: String) -> void:
	_denied[FernAddress.normalize(text)] = {"grund": reason, "text": message}


## Returns and forgets the last rejection for [param text] ({grund, text}); {} if none.
static func take_denied(text: String) -> Dictionary:
	var key := FernAddress.normalize(text)
	var out: Dictionary = _denied.get(key, {})
	_denied.erase(key)
	return out


static func _all() -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_BYTES:
		return {}
	var data: Variant = JSON.parse_string(f.get_as_text())
	return data if data is Dictionary else {}


static func _write(all: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var stored := f.store_string(JSON.stringify(all, "\t"))
	f.close()
	return stored and DirAccess.rename_absolute(tmp, path) == OK
