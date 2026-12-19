class_name SessionStore
extends RefCounted
## Remembered logins ("Stay logged in") in `user://sitzungen.json`: per server
## {konto, nick, sitzung, ablauf}. Only the session, never the password.

const PATH := "user://sitzungen.json"
const MAX_BYTES := 256 * 1024
## Key of the built-in server (single player).
const LOCAL := "lokal"

## File path; tests set their own.
static var path: String = PATH


## The remembered, not yet expired login at [param server]; otherwise {}.
static func read(server: String, now: float = Time.get_unix_time_from_system()) -> Dictionary:
	var entry: Variant = _all().get(server)
	if not entry is Dictionary:
		return {}
	var e: Dictionary = entry
	for key: String in ["konto", "nick", "sitzung"]:
		if not e.get(key) is String:
			return {}
	if float(e.get("ablauf", 0)) <= now:
		return {}
	return {"konto": e["konto"], "nick": e["nick"], "sitzung": e["sitzung"], "ablauf": e["ablauf"]}


static func store(server: String, login: Dictionary) -> bool:
	var all := _all()
	all[server] = {
		"konto": str(login["konto"]),
		"nick": str(login["nick"]),
		"sitzung": str(login["sitzung"]),
		"ablauf": int(login["ablauf"]),
	}
	return _write(all)


static func forget(server: String) -> bool:
	var all := _all()
	return not all.erase(server) or _write(all)


## Forgets all sessions of central accounts (`k<number>`) on logging out of the Nivo account.
static func forget_central() -> bool:
	var all := _all()
	for key: Variant in all.keys():
		var e: Variant = all[key]
		if e is Dictionary and JoinRules.is_central_id(str((e as Dictionary).get("konto", ""))):
			all.erase(key)
	return _write(all)


static func _all() -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_BYTES:
		return {}
	var data: Variant = JSON.parse_string(f.get_as_text())
	return data if data is Dictionary else {}


static func _write(all: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	return f != null and f.store_string(JSON.stringify(all, "\t"))
