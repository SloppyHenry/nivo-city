class_name PhoneMessage
extends RefCounted
## Messages only companion apps use (docs/companion/PROTOCOL.md): app store, messages between
## players and the player directory. [LifeMessage.FIELDS] knows them too.

const APP_AENDERN := "app_aendern"
const NACHRICHT_SENDEN := "nachricht_senden"
const POST_GELESEN := "post_gelesen"
const SPIELER_LISTE := "spieler_liste"
const NACHRICHT_NEU := "nachricht_neu"
const POST_STAND := "post_stand"
const ANGEBOT := "angebot"
const SPIELER := "spieler"

const REQUESTS := [APP_AENDERN, NACHRICHT_SENDEN, POST_GELESEN, SPIELER_LISTE]


static func change_app(
	request_id: int, player_id: String, app: String, install: bool
) -> Dictionary:
	return {
		"typ": APP_AENDERN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"app": app,
		"installieren": int(install),
	}


static func send(request_id: int, player_id: String, to: String, text: String) -> Dictionary:
	return {
		"typ": NACHRICHT_SENDEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"an": to,
		"text": text,
	}


static func read(request_id: int, player_id: String, with: String) -> Dictionary:
	return {"typ": POST_GELESEN, "anfrage_id": request_id, "spieler_id": player_id, "mit": with}


static func players(request_id: int, player_id: String) -> Dictionary:
	return {"typ": SPIELER_LISTE, "anfrage_id": request_id, "spieler_id": player_id}


## [param name] is the display name of the other side.
static func arrived(player_id: String, message: Dictionary, name: String) -> Dictionary:
	var entry := message.duplicate(true)
	entry["name"] = name
	return {"typ": NACHRICHT_NEU, "spieler_id": player_id, "nachricht": entry}
