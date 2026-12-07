class_name LifeMessage
extends RefCounted
## Messages about the player section `leben` (docs/concepts/PHASE0_SYSTEMS.md): shifts and
## contacts. Field kinds are checked by [method GameMessage.problem].

const SCHICHT_STARTEN := "schicht_starten"
const SCHICHT_BEENDEN := "schicht_beenden"
const KONTAKT_AENDERN := "kontakt_aendern"
const LEBEN_GEAENDERT := "leben_geaendert"

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT

const FIELDS: Dictionary = {
	SCHICHT_STARTEN: {"anfrage_id": W, "spieler_id": T, "job": T},
	SCHICHT_BEENDEN: {"anfrage_id": W, "spieler_id": T},
	KONTAKT_AENDERN: {"anfrage_id": W, "spieler_id": T, "kontakt": T, "merken": W},
	LEBEN_GEAENDERT: {"spieler_id": T, "leben": GameMessage.Kind.MAP},
}
const OPTIONAL: Dictionary = {LEBEN_GEAENDERT: {"anfrage_id": W}}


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
