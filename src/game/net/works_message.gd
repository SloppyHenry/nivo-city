class_name WorksMessage
extends RefCounted
## Messages of the machinery in the works ([WorksDesk]): calling a hoist and the state for everyone.

## Sends the hoist of the works `anlage` to the stop `halt` (0 = lowest).
const AUFZUG_RUFEN := "aufzug_rufen"
## Works the machine `geraet` of `anlage`: it goes on to its next position.
const GERAET_BEDIENEN := "geraet_bedienen"
## Asks for the state.
const WERK_HOLEN := "werk_holen"
## `anlagen`: [{id, von, nach, seit, schranken: [1 = up], geraete: {name: [von, nach, seit]}}],
## `seit` = age of the last ride or move (s).
const WERK_STAND := "werk_stand"

const REQUESTS: Array[String] = [AUFZUG_RUFEN, GERAET_BEDIENEN, WERK_HOLEN]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT

const FIELDS: Dictionary = {
	AUFZUG_RUFEN: {"anfrage_id": W, "spieler_id": T, "anlage": T, "halt": W},
	GERAET_BEDIENEN: {"anfrage_id": W, "spieler_id": T, "anlage": T, "geraet": T},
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


static func work(request_id: int, player_id: String, site: String, device: String) -> Dictionary:
	return {
		"typ": GERAET_BEDIENEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"anlage": site,
		"geraet": device,
	}


static func ask(request_id: int, player_id: String) -> Dictionary:
	return {"typ": WERK_HOLEN, "anfrage_id": request_id, "spieler_id": player_id}


static func state(player_id: String, sites: Array) -> Dictionary:
	return {"typ": WERK_STAND, "spieler_id": player_id, "anlagen": sites}
