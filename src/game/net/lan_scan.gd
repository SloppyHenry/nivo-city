class_name LanScan
extends RefCounted
## Find listen servers on the home network, without internet and without a coordinator: the Rust
## class `IrohLanScan` listens via mDNS. Servers found are dialled by their full server ID
## ([IrohGameLink]); passwords travel encrypted (QUIC), never in plain text over ws.

const NATIVE := &"IrohLanScan"
const MAX_ENTRIES := 50

## Server IDs seen on the home network: dial them without a coordinator.
static var seen: Dictionary[String, bool] = {}

var _native: Object


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## "" = searching, otherwise the reason (no library, no network).
func start() -> String:
	if not available():
		return FernAddress.NO_LIBRARY
	if _native == null:
		_native = ClassDB.instantiate(NATIVE)
	return str(_native.call(&"start"))


func stop() -> void:
	if _native != null:
		_native.call(&"stop")


## Servers found: {name, adresse (full ID), passwort}, sorted by name.
func servers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _native == null:
		return out
	var data: Variant = JSON.parse_string(str(_native.call(&"servers_json")))
	if not data is Array:
		return out
	for raw: Variant in data:
		var entry := parse_entry(raw)
		if not entry.is_empty():
			seen[str(entry["adresse"])] = true
			out.append(entry)
		if out.size() >= MAX_ENTRIES:
			break
	return out


## An entry from the Rust side, cleaned up; {} if the ID is no good.
static func parse_entry(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	var id := FernAddress.normalize(str(d.get("id", "")))
	if id.is_empty() or FernAddress.is_code(id):
		return {}
	var shown := ChatMessage.clean(str(d.get("name", ""))).left(40)
	return {
		"name": shown if not shown.is_empty() else id.left(8),
		"adresse": id,
		"passwort": bool(d.get("passwort", false)),
	}


## Short line for the list, e.g. "Wohnzimmer  Heimnetz · Passwort".
static func line(entry: Dictionary) -> String:
	var parts: Array[String] = ["Heimnetz"]
	if bool(entry["passwort"]):
		parts.append("Passwort")
	return "%s  %s" % [entry["name"], " · ".join(parts)]


## true if [param id] (full ID, normal form) was found on the home network.
static func is_lan(id: String) -> bool:
	return seen.has(id)
