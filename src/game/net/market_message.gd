class_name MarketMessage
extends RefCounted
## Messages of the order market (docs/concepts/PHASE3_MARKT.md), used by companion apps.
## [LifeMessage.FIELDS] knows their fields.

const MARKT_HOLEN := "markt_holen"
const AUFTRAG_EINSTELLEN := "auftrag_einstellen"
const AUFTRAG_AENDERN := "auftrag_aendern"
const MARKT_STAND := "markt_stand"

const REQUESTS := [MARKT_HOLEN, AUFTRAG_EINSTELLEN, AUFTRAG_AENDERN]


static func fetch(request_id: int, player_id: String) -> Dictionary:
	return {"typ": MARKT_HOLEN, "anfrage_id": request_id, "spieler_id": player_id}


## [param order] {titel, text, art, lohn, tage}
static func post(request_id: int, player_id: String, order: Dictionary) -> Dictionary:
	var out := {"typ": AUFTRAG_EINSTELLEN, "anfrage_id": request_id, "spieler_id": player_id}
	for key: String in ["titel", "text", "art", "lohn", "tage"]:
		out[key] = order[key]
	return out


static func act(request_id: int, player_id: String, order: String, action: String) -> Dictionary:
	return {
		"typ": AUFTRAG_AENDERN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"auftrag": order,
		"aktion": action,
	}


## The orders [param player_id] sees, with names.
static func board(player_id: String, orders: Array) -> Dictionary:
	return {"typ": MARKT_STAND, "spieler_id": player_id, "auftraege": orders}
