class_name LifeMessage
extends RefCounted
## Messages about the player sections `leben` (docs/concepts/PHASE0_SYSTEMS.md) and `handy`
## (docs/companion/PROTOCOL.md): shifts, contacts and phone settings. Field kinds are checked by
## [method GameMessage.problem].

const SCHICHT_STARTEN := "schicht_starten"
const SCHICHT_BEENDEN := "schicht_beenden"
const KONTAKT_AENDERN := "kontakt_aendern"
const LEBEN_GEAENDERT := "leben_geaendert"
const HANDY_AENDERN := "handy_aendern"
const HANDY_GEAENDERT := "handy_geaendert"

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT
const M := GameMessage.Kind.MAP

const FIELDS: Dictionary = {
	SCHICHT_STARTEN: {"anfrage_id": W, "spieler_id": T, "job": T},
	SCHICHT_BEENDEN: {"anfrage_id": W, "spieler_id": T},
	KONTAKT_AENDERN: {"anfrage_id": W, "spieler_id": T, "kontakt": T, "merken": W},
	LEBEN_GEAENDERT: {"spieler_id": T, "leben": M},
	HANDY_AENDERN: {"anfrage_id": W, "spieler_id": T, "aenderung": M},
	HANDY_GEAENDERT: {"spieler_id": T, "handy": M},
}
const OPTIONAL: Dictionary = {
	LEBEN_GEAENDERT: {"anfrage_id": W}, HANDY_GEAENDERT: {"anfrage_id": W}
}


static func start_shift(request_id: int, player_id: String, job: String) -> Dictionary:
	return {"typ": SCHICHT_STARTEN, "anfrage_id": request_id, "spieler_id": player_id, "job": job}


static func end_shift(request_id: int, player_id: String) -> Dictionary:
	return {"typ": SCHICHT_BEENDEN, "anfrage_id": request_id, "spieler_id": player_id}


## Remember ([param add]) or forget [param contact].
static func contact(
	request_id: int, player_id: String, contact_id: String, add: bool
) -> Dictionary:
	return {
		"typ": KONTAKT_AENDERN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"kontakt": contact_id,
		"merken": int(add),
	}


static func changed(player_id: String, life: Dictionary) -> Dictionary:
	return {"typ": LEBEN_GEAENDERT, "spieler_id": player_id, "leben": life}


static func phone(request_id: int, player_id: String, change: Dictionary) -> Dictionary:
	return {
		"typ": HANDY_AENDERN, "anfrage_id": request_id, "spieler_id": player_id, "aenderung": change
	}


static func phone_changed(player_id: String, settings: Dictionary) -> Dictionary:
	return {"typ": HANDY_GEAENDERT, "spieler_id": player_id, "handy": settings}
