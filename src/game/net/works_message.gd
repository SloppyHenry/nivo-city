class_name WorksMessage
extends RefCounted
## Messages of the machinery in the works ([WorksDesk]): calling a hoist and the state for everyone.

## Sends the hoist of the works `anlage` to the stop `halt` (0 = lowest).
const AUFZUG_RUFEN := "aufzug_rufen"
## Asks for the state.
const WERK_HOLEN := "werk_holen"
## `anlagen`: [{id, von, nach, seit, schranken: [1 = up]}], `seit` = age of the last ride (s).
const WERK_STAND := "werk_stand"

const REQUESTS: Array[String] = [AUFZUG_RUFEN, WERK_HOLEN]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT

const FIELDS: Dictionary = {
	AUFZUG_RUFEN: {"anfrage_id": W, "spieler_id": T, "anlage": T, "halt": W},
	WERK_HOLEN: {"anfrage_id": W, "spieler_id": T},
	WERK_STAND: {"spieler_id": T, "anlagen": GameMessage.Kind.LIST},
}
const OPTIONAL: Dictionary = {WERK_STAND: {"anfrage_id": W}}


static func call_lift(request_id: int, player_id: String, site: String, stop: int) -> Dictionary:
	return {
		"typ": AUFZUG_RUFEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"anlage": site,
		"halt": stop,
	}


static func ask(request_id: int, player_id: String) -> Dictionary:
	return {"typ": WERK_HOLEN, "anfrage_id": request_id, "spieler_id": player_id}


static func state(player_id: String, sites: Array) -> Dictionary:
	return {"typ": WERK_STAND, "spieler_id": player_id, "anlagen": sites}
