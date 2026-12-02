class_name GameMessage
extends RefCounted
## Nachrichten zwischen Client und Server: Typen, Bau- und Prüfhilfen.
##
## Eine Nachricht ist ein Dictionary aus JSON-Grundtypen mit dem Pflichtfeld `typ`;
## Anfragen tragen zusätzlich `anfrage_id`. [method encode] und [method decode] sind der
## Weg über die Leitung: was nicht passt, ergibt "" bzw. {}.

const HALLO := "hallo"
const WILLKOMMEN := "willkommen"
const ZUSTAND := "zustand"
const BEWEGUNG := "bewegung"
const TESTBUCHUNG := "testbuchung"
const GELD_GEAENDERT := "geld_geaendert"
const FEHLER := "fehler"
const AUSKUNFT := "auskunft"
const AUSKUNFT_ANTWORT := "auskunft_antwort"
const PING := "ping"
const PONG := "pong"
const MITSPIELER := "mitspieler"
const AVATAR_AENDERN := "avatar_aendern"
const PROFIL := "profil"
const KARTE_HOLEN := "karte_holen"
const KARTE_STUECK := "karte_stueck"
## Spieler-ID im Einzelspieler.
const LOCAL_PLAYER := "lokal"

## Feldarten: Text, Ganzzahl, Kommazahl, Dictionary, Array.
enum Kind { TEXT, WHOLE, NUMBER, MAP, LIST }

## Pflichtfelder je Typ (ohne `typ`).
const FIELDS: Dictionary = {
	HALLO: {"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT},
	WILLKOMMEN: {"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT, "zustand": Kind.MAP},
	ZUSTAND: {"spieler_id": Kind.TEXT, "zustand": Kind.MAP},
	BEWEGUNG:
	{
		"anfrage_id": Kind.WHOLE,
		"spieler_id": Kind.TEXT,
		"x": Kind.NUMBER,
		"z": Kind.NUMBER,
		"yaw": Kind.NUMBER,
		"modus": Kind.WHOLE,
	},
	TESTBUCHUNG: {"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT},
	GELD_GEAENDERT:
	{
		"spieler_id": Kind.TEXT,
		"bar": Kind.WHOLE,
		"konto": Kind.WHOLE,
		"betrag": Kind.WHOLE,
		"grund": Kind.TEXT,
	},
	FEHLER: {"code": Kind.TEXT, "text": Kind.TEXT},
	AUSKUNFT: {"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT},
	AUSKUNFT_ANTWORT:
	{
		"anfrage_id": Kind.WHOLE,
		"spieler_id": Kind.TEXT,
		"karte": Kind.MAP,
		"spieler": Kind.WHOLE,
		"grund": Kind.TEXT,
	},
	PING: {"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT},
	PONG: {"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT},
	MITSPIELER: {"spieler_id": Kind.TEXT, "liste": Kind.LIST},
	AVATAR_AENDERN: {"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT, "avatar": Kind.MAP},
	PROFIL: {"spieler_id": Kind.TEXT, "id": Kind.TEXT, "name": Kind.TEXT, "avatar": Kind.MAP},
	KARTE_HOLEN: {"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT, "ab": Kind.WHOLE},
	KARTE_STUECK:
	{
		"anfrage_id": Kind.WHOLE,
		"spieler_id": Kind.TEXT,
		"ab": Kind.WHOLE,
		"teile": Kind.WHOLE,
		"groesse": Kind.WHOLE,
		"pruefsumme": Kind.TEXT,
		"daten": Kind.TEXT,
	},
}
## Felder, die ein Typ zusätzlich tragen darf.
const OPTIONAL: Dictionary = {
	HALLO: {"name": Kind.TEXT, "avatar": Kind.MAP, "token": Kind.TEXT},
	WILLKOMMEN: {"karte": Kind.MAP, "token": Kind.TEXT},
	GELD_GEAENDERT: {"anfrage_id": Kind.WHOLE},
	FEHLER: {"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT, "lage": Kind.MAP},
}
## Größte Verschachtelung und größte Länge einer kodierten Nachricht.
const MAX_DEPTH := 8
const MAX_LENGTH := 64 * 1024
## Größter Betrag, den eine Ganzzahl über JSON verlustfrei übersteht (2^53).
const MAX_WHOLE := 9007199254740992.0


## Anmeldung: Name, Ausweis ([PlayerToken]), gewünschte Figur (leer = die bekannte).
static func hello(
	request_id: int, player_id: String, name: String = "", token: String = "", avatar := {}
) -> Dictionary:
	var out := {"typ": HALLO, "anfrage_id": request_id, "spieler_id": player_id}
	if not name.is_empty():
		out["name"] = name
	if not avatar.is_empty():
		out["avatar"] = avatar
	if not token.is_empty():
		out["token"] = token
	return out


## Bitte, die eigene Figur zu wechseln.
static func avatar_change(request_id: int, player_id: String, avatar: Dictionary) -> Dictionary:
	return {
		"typ": AVATAR_AENDERN, "anfrage_id": request_id, "spieler_id": player_id, "avatar": avatar
	}


## An [param to]: Name und Figur des Mitspielers [param other].
static func profile(to: String, other: String, name: String, avatar: Dictionary) -> Dictionary:
	return {"typ": PROFIL, "spieler_id": to, "id": other, "name": name, "avatar": avatar}


## Frage vor dem Beitritt: Welche Karte läuft, ist Platz für [param player_id]?
static func query(request_id: int, player_id: String) -> Dictionary:
	return {"typ": AUSKUNFT, "anfrage_id": request_id, "spieler_id": player_id}


## [param reason] ist "", wenn ein Beitritt möglich ist.
static func query_reply(
	request: Dictionary, map: Dictionary, count: int, reason: String
) -> Dictionary:
	return {
		"typ": AUSKUNFT_ANTWORT,
		"anfrage_id": int(request["anfrage_id"]),
		"spieler_id": str(request["spieler_id"]),
		"karte": map,
		"spieler": count,
		"grund": reason,
	}


static func ping(request_id: int, player_id: String) -> Dictionary:
	return {"typ": PING, "anfrage_id": request_id, "spieler_id": player_id}


static func pong(request: Dictionary) -> Dictionary:
	return {
		"typ": PONG,
		"anfrage_id": int(request["anfrage_id"]),
		"spieler_id": str(request["spieler_id"]),
	}


## Lage der anderen: Einträge {id, name, x, z, yaw, modus}.
static func players(player_id: String, list: Array) -> Dictionary:
	return {"typ": MITSPIELER, "spieler_id": player_id, "liste": list}


static func welcome(request_id: int, player_id: String, state: Dictionary) -> Dictionary:
	return {"typ": WILLKOMMEN, "anfrage_id": request_id, "spieler_id": player_id, "zustand": state}


static func state(player_id: String, snapshot: Dictionary) -> Dictionary:
	return {"typ": ZUSTAND, "spieler_id": player_id, "zustand": snapshot}


## Gemeldete Lage: [param pos] in der xz-Ebene, [param mode] wie [enum PlayerModeSwitch.Mode].
static func movement(
	request_id: int, player_id: String, pos: Vector2, yaw: float, mode: int
) -> Dictionary:
	return {
		"typ": BEWEGUNG,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"x": pos.x,
		"z": pos.y,
		"yaw": yaw,
		"modus": mode,
	}


static func test_booking(request_id: int, player_id: String) -> Dictionary:
	return {"typ": TESTBUCHUNG, "anfrage_id": request_id, "spieler_id": player_id}


## [param money] = {"bar", "konto"}; [param amount] ist die Änderung samt Vorzeichen.
static func money_changed(
	player_id: String, money: Dictionary, amount: int, reason: String
) -> Dictionary:
	return {
		"typ": GELD_GEAENDERT,
		"spieler_id": player_id,
		"bar": int(money["bar"]),
		"konto": int(money["konto"]),
		"betrag": amount,
		"grund": reason,
	}


## Ablehnung; [param request] ist die abgelehnte Anfrage (für `anfrage_id` und Spieler).
static func error(code: String, text: String, request: Dictionary = {}) -> Dictionary:
	var out := {"typ": FEHLER, "code": code, "text": text}
	for key: String in ["anfrage_id", "spieler_id"]:
		if request.has(key):
			out[key] = request[key]
	return out


## "" wenn [param msg] gültig ist, sonst der Grund.
static func problem(msg: Dictionary) -> String:
	var type: Variant = msg.get("typ")
	if not type is String or not FIELDS.has(type):
		return "unbekannter oder fehlender Typ"
	var required: Dictionary = FIELDS[type]
	var optional: Dictionary = OPTIONAL.get(type, {})
	for key: String in required:
		if not msg.has(key):
			return "Feld fehlt: %s" % key
	for key: Variant in msg:
		if key is String and key == "typ":
			continue
		var kind: Variant = required.get(key, optional.get(key))
		if kind == null:
			return "unbekanntes Feld: %s" % str(key)
		if not _fits(msg[key], kind):
			return "falscher Typ: %s" % str(key)
	return ""


## Nachricht als JSON-Text; "" wenn sie ungültig oder zu groß ist.
static func encode(msg: Dictionary) -> String:
	if not problem(msg).is_empty():
		return ""
	var text := JSON.stringify(msg, "", false, true)
	return text if text.length() <= MAX_LENGTH else ""


## JSON-Text zurück in eine Nachricht mit den Feldtypen aus [constant FIELDS]; {} wenn kaputt.
## Zahlen in verschachtelten Dictionaries kommen als float an, Leser wandeln sie um.
static func decode(text: String) -> Dictionary:
	if text.is_empty() or text.length() > MAX_LENGTH:
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var msg: Dictionary = json.data
	if not problem(msg).is_empty():
		return {}
	var kinds: Dictionary = (FIELDS[msg["typ"]] as Dictionary).duplicate()
	kinds.merge(OPTIONAL.get(msg["typ"], {}))
	for key: String in kinds:
		if not msg.has(key):
			continue
		if kinds[key] == Kind.WHOLE:
			msg[key] = int(msg[key])
		elif kinds[key] == Kind.NUMBER:
			msg[key] = float(msg[key])
	return msg


static func _fits(value: Variant, kind: Kind) -> bool:
	match kind:
		Kind.TEXT:
			return value is String
		Kind.WHOLE:
			return _is_number(value) and absf(float(value)) <= MAX_WHOLE and _is_whole(value)
		Kind.NUMBER:
			return _is_number(value)
		Kind.LIST:
			return value is Array and _is_json(value, 0)
		_:
			return value is Dictionary and _is_json(value, 0)


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _is_whole(value: Variant) -> bool:
	return value is int or floorf(float(value)) == float(value)


## Nur null, Bool, endliche Zahl, String, Array und Dictionary mit String-Schlüsseln.
static func _is_json(value: Variant, depth: int) -> bool:
	if depth > MAX_DEPTH:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			return (value as Array).all(
				func(item: Variant) -> bool: return _is_json(item, depth + 1)
			)
		TYPE_DICTIONARY:
			var map: Dictionary = value
			return map.keys().all(
				func(k: Variant) -> bool: return k is String and _is_json(map[k], depth + 1)
			)
		_:
			return false
