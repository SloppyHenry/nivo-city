class_name TokenStore
extends RefCounted
## Die Tokens dieses Rechners unter `user://server_tokens.json`, je Server-Adresse und
## `spieler_id` ([PlayerToken]). Wer die Datei verliert, verliert den Namen auf dem Server.

const PATH := "user://server_tokens.json"
const MAX_BYTES := 256 * 1024

## Dateipfad; Tests setzen einen eigenen.
static var path: String = PATH


## Schlüssel eines Servers.
static func server_key(address: String, port: int) -> String:
	return "%s:%d" % [address.strip_edges().to_lower(), port]


## Das gespeicherte Token, sonst "".
static func read(server: String, player_id: String) -> String:
	var entry: Variant = _all().get(server)
	if not entry is Dictionary:
		return ""
	var token: Variant = (entry as Dictionary).get(player_id)
	return token if token is String else ""


static func store(server: String, player_id: String, token: String) -> bool:
	var all := _all()
	if not all.get(server) is Dictionary:
		all[server] = {}
	all[server][player_id] = token
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var stored := f.store_string(JSON.stringify(all, "\t"))
	f.close()
	return stored and DirAccess.rename_absolute(tmp, path) == OK


static func _all() -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK or not json.data is Dictionary:
		return {}
	return json.data
