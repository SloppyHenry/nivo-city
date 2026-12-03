class_name ServerDirectory
extends RefCounted
## Öffentliche Serverliste (Koordinator, `GET <url>/server`): Antwort lesen und säubern.
## Das Abholen macht [ServerBrowser] mit einem `HTTPRequest`.

const MAX_URL := 255
const MAX_ENTRIES := 200


## [param url] ohne Leerraum und ohne Schrägstrich am Ende; "" wenn kein http(s).
static func clean_url(url: String) -> String:
	var text := url.strip_edges().left(MAX_URL).trim_suffix("/")
	if not (text.begins_with("http://") or text.begins_with("https://")) or " " in text:
		return ""
	return text


static func list_url(base: String) -> String:
	return clean_url(base) + "/server"


## Einträge aus der Antwort [param body]: {name, adresse, spieler, max, karte, passwort}.
static func parse(body: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Variant = JSON.parse_string(body)
	if not data is Dictionary or not (data as Dictionary).get("server") is Array:
		return out
	for raw: Variant in (data as Dictionary)["server"]:
		var entry := _entry(raw)
		if not entry.is_empty():
			out.append(entry)
		if out.size() >= MAX_ENTRIES:
			break
	return out


static func _entry(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	var address := str(d.get("adresse", ""))
	if not (address.begins_with("ws://") or address.begins_with("wss://")):
		return {}
	return {
		"name": ChatMessage.clean(str(d.get("name", ""))).left(40),
		"adresse": address.left(200),
		"spieler": clampi(int(d.get("spieler", 0)), 0, 1000),
		"max": clampi(int(d.get("max", 0)), 0, 1000),
		"karte": ChatMessage.clean(str(d.get("karte", ""))).left(40),
		"passwort": bool(d.get("passwort", false)),
	}


## Kurzzeile für die Liste, z. B. „Nachtstadt  3/16 · neontal · Passwort · 42 ms“.
static func line(entry: Dictionary, ping_ms: int) -> String:
	var parts: Array[String] = ["%d/%d" % [entry["spieler"], entry["max"]]]
	if not str(entry["karte"]).is_empty():
		parts.append(str(entry["karte"]))
	if bool(entry["passwort"]):
		parts.append("Passwort")
	parts.append("%d ms" % ping_ms if ping_ms >= 0 else "… ms")
	return "%s  %s" % [entry["name"], " · ".join(parts)]
