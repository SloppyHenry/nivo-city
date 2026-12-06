class_name LanScan
extends RefCounted
## Listen-Server im Heimnetz finden, ohne Internet und ohne Koordinator: Die Rust-Klasse
## `IrohLanScan` lauscht per mDNS. Gefundene Server wählt man über ihre volle Server-ID
## ([IrohGameLink]); Passwörter gehen so verschlüsselt (QUIC), nie im Klartext über ws.

const NATIVE := &"IrohLanScan"
const MAX_ENTRIES := 50

## Server-IDs, die im Heimnetz gesehen wurden: dorthin ohne Koordinator wählen.
static var seen: Dictionary[String, bool] = {}

var _native: Object


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## "" = sucht, sonst der Grund (keine Bibliothek, kein Netz).
func start() -> String:
	if not available():
		return FernAddress.NO_LIBRARY
	if _native == null:
		_native = ClassDB.instantiate(NATIVE)
	return str(_native.call(&"start"))


func stop() -> void:
	if _native != null:
		_native.call(&"stop")


## Gefundene Server: {name, adresse (volle ID), passwort}, nach Name sortiert.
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


## Ein Eintrag der Rust-Seite, gesäubert; {} wenn die ID nicht taugt.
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


## Kurzzeile für die Liste, z. B. „Wohnzimmer  Heimnetz · Passwort“.
static func line(entry: Dictionary) -> String:
	var parts: Array[String] = ["Heimnetz"]
	if bool(entry["passwort"]):
		parts.append("Passwort")
	return "%s  %s" % [entry["name"], " · ".join(parts)]


## true, wenn [param id] (volle ID, Normalform) im Heimnetz gefunden wurde.
static func is_lan(id: String) -> bool:
	return seen.has(id)
