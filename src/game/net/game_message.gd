class_name GameMessage
extends RefCounted
## Messages between client and server: types, build and validation helpers.
## A message is a dictionary of JSON base types with the required field `typ`; requests also carry
## `anfrage_id`. [method encode] and [method decode]: anything that doesn't fit gives "" or {}.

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
## Cars and people from the server (TrafficCodec in `daten`).
const VERKEHR := "verkehr"
const LOCAL_PLAYER := "lokal"  # player ID in single player

## Feldarten: Text, Ganzzahl, Kommazahl, Dictionary, Array.
enum Kind { TEXT, WHOLE, NUMBER, MAP, LIST }

## Required fields per type (without `typ`).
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
	VERKEHR: {"spieler_id": Kind.TEXT, "daten": Kind.TEXT},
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
## Fields a type may carry in addition.
const OPTIONAL: Dictionary = {
	HALLO: {"name": Kind.TEXT, "avatar": Kind.MAP, "token": Kind.TEXT},
	WILLKOMMEN: {"karte": Kind.MAP},
	GELD_GEAENDERT: {"anfrage_id": Kind.WHOLE},
	BEWEGUNG: {"ort": Kind.MAP, "sprung": Kind.WHOLE, "hoehe": Kind.NUMBER, "haltung": Kind.WHOLE},
	PROFIL: {"auto": Kind.MAP},
	FEHLER:
	{"anfrage_id": Kind.WHOLE, "spieler_id": Kind.TEXT, "lage": Kind.MAP, "feld": Kind.TEXT},
}
## Maximum nesting and maximum length of an encoded message.
const MAX_DEPTH := 8
const MAX_LENGTH := 64 * 1024
## Largest magnitude an integer survives losslessly through JSON (2^53).
const MAX_WHOLE := 9007199254740992.0


## Login: name, session from [AccountMessage], requested figure (empty = the known one).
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


## Request to change the own figure.
static func avatar_change(request_id: int, player_id: String, avatar: Dictionary) -> Dictionary:
	return {
		"typ": AVATAR_AENDERN, "anfrage_id": request_id, "spieler_id": player_id, "avatar": avatar
	}


## To [param to]: name and figure of other player [param other].
static func profile(to: String, other: String, name: String, avatar: Dictionary) -> Dictionary:
	return {"typ": PROFIL, "spieler_id": to, "id": other, "name": name, "avatar": avatar}


## Question before joining: which map is running, is there room for [param player_id]?
static func query(request_id: int, player_id: String) -> Dictionary:
	return {"typ": AUSKUNFT, "anfrage_id": request_id, "spieler_id": player_id}


## [param reason] is "" if joining is possible.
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


## Positions of the others: entries {id, name, x, z, yaw, modus}.
static func players(player_id: String, list: Array) -> Dictionary:
	return {"typ": MITSPIELER, "spieler_id": player_id, "liste": list}


## Verkehrsstand [param data] (Base64, [TrafficCodec]) an [param player_id].
static func traffic(player_id: String, data: String) -> Dictionary:
	return {"typ": VERKEHR, "spieler_id": player_id, "daten": data}


static func welcome(request_id: int, player_id: String, state: Dictionary) -> Dictionary:
	return {"typ": WILLKOMMEN, "anfrage_id": request_id, "spieler_id": player_id, "zustand": state}


static func state(player_id: String, snapshot: Dictionary) -> Dictionary:
	return {"typ": ZUSTAND, "spieler_id": player_id, "zustand": snapshot}


## Reported position: [param pos] in the xz plane, [param mode] like [enum PlayerModeSwitch.Mode].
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


## [param money] = {"bar", "konto"}; [param amount] is the signed change.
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


## Rejection; [param request] is the rejected request (for `anfrage_id` and player).
static func error(code: String, text: String, request: Dictionary = {}) -> Dictionary:
	var out := {"typ": FEHLER, "code": code, "text": text}
	for key: String in ["anfrage_id", "spieler_id"]:
		if request.has(key):
			out[key] = request[key]
	return out


## Required fields of [param type], including account, chat and life messages.
static func required_of(type: String) -> Dictionary:
	var own: Dictionary = FIELDS.get(type, AccountMessage.FIELDS.get(type, {}))
	return own if not own.is_empty() else _extra_of(type)


static func _extra_of(type: String) -> Dictionary:
	var night: Dictionary = NightMessage.FIELDS.get(type, ParkingMessage.FIELDS.get(type, {}))
	var shop: Dictionary = ShopMessage.FIELDS.get(type, night)
	var music: Dictionary = MusicMessage.FIELDS.get(type, WeatherMessage.FIELDS.get(type, shop))
	var home: Dictionary = HomeMessage.FIELDS.get(type, InstrumentMessage.FIELDS.get(type, music))
	var life: Dictionary = LifeMessage.FIELDS.get(type, MobilMessage.FIELDS.get(type, home))
	var pet: Dictionary = PetMessage.FIELDS.get(type, ResidentMessage.FIELDS.get(type, life))
	return ChatMessage.FIELDS.get(type, TuningMessage.FIELDS.get(type, pet))


## Optional fields of [param type] from all message classes.
static func optional_of(type: String) -> Dictionary:
	var out: Dictionary = OPTIONAL.get(type, AccountMessage.OPTIONAL.get(type, {})).duplicate()
	out.merge(ChatMessage.OPTIONAL.get(type, {}))
	out.merge(LifeMessage.OPTIONAL.get(type, {}))
	out.merge(MobilMessage.OPTIONAL.get(type, {}))
	out.merge(HomeMessage.OPTIONAL.get(type, {}))
	out.merge(WeatherMessage.OPTIONAL.get(type, {}))
	out.merge(PetMessage.OPTIONAL.get(type, {}))
	out.merge(ResidentMessage.OPTIONAL.get(type, {}))
	out.merge(ParkingMessage.OPTIONAL.get(type, {}))
	return out


## "" if [param msg] is valid, otherwise the reason.
static func problem(msg: Dictionary) -> String:
	var type: Variant = msg.get("typ")
	if not type is String:
		return "unbekannter oder fehlender Typ"
	var required: Dictionary = required_of(type)
	if required.is_empty():
		return "unbekannter oder fehlender Typ"
	for key: String in required:
		if not msg.has(key):
			return "Feld fehlt: %s" % key
	var optional: Dictionary = {}
	for key: Variant in msg:
		if key is String and key == "typ":
			continue
		var kind: Variant = required.get(key)
		if kind == null:
			if optional.is_empty():
				optional = optional_of(type)
			kind = optional.get(key)
		if kind == null:
			return "unbekanntes Feld: %s" % str(key)
		if not JsonKinds.fits(msg[key], kind):
			return "falscher Typ: %s" % str(key)
	return ""


## Message as JSON text; "" if it is invalid or too large.
static func encode(msg: Dictionary) -> String:
	if not problem(msg).is_empty():
		return ""
	var text := JSON.stringify(msg, "", false, true)
	return text if text.length() <= MAX_LENGTH else ""


## JSON text back into a message with the field types from [constant FIELDS]; {} if broken.
## Numbers in nested dictionaries arrive as float; readers convert them.
static func decode(text: String) -> Dictionary:
	if text.is_empty() or text.length() > MAX_LENGTH:
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var msg: Dictionary = json.data
	if not problem(msg).is_empty():
		return {}
	var kinds: Dictionary = required_of(msg["typ"]).duplicate()
	kinds.merge(optional_of(msg["typ"]))
	for key: String in kinds:
		if not msg.has(key):
			continue
		if kinds[key] == Kind.WHOLE:
			msg[key] = int(msg[key])
		elif kinds[key] == Kind.NUMBER:
			msg[key] = float(msg[key])
	return msg
