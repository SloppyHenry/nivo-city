class_name RideMessage
extends RefCounted
## Messages of the rides ([RidesDesk]): working a switch and the state for everyone.

## Works the switch `schalter` at the desk of the ride `anlage`.
const FAHRT_BEDIENEN := "fahrt_bedienen"
## Asks for the state.
const FAHRT_HOLEN := "fahrt_holen"
## `anlagen`: [{id, rad: {…}, stufe, schranken, licht, durchsage, angehalten}], `rad` as the
## clients let it run on (native/rust/src/rides/wheel.rs).
const FAHRT_STAND := "fahrt_stand"

const REQUESTS: Array[String] = [FAHRT_BEDIENEN, FAHRT_HOLEN]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT

const FIELDS: Dictionary = {
	FAHRT_BEDIENEN: {"anfrage_id": W, "spieler_id": T, "anlage": T, "schalter": T},
	FAHRT_HOLEN: {"anfrage_id": W, "spieler_id": T},
	FAHRT_STAND: {"spieler_id": T, "anlagen": GameMessage.Kind.LIST},
}
const OPTIONAL: Dictionary = {FAHRT_STAND: {"anfrage_id": W}}


static func work(request_id: int, player_id: String, site: String, key: String) -> Dictionary:
	return {
		"typ": FAHRT_BEDIENEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"anlage": site,
		"schalter": key,
	}


static func ask(request_id: int, player_id: String) -> Dictionary:
	return {"typ": FAHRT_HOLEN, "anfrage_id": request_id, "spieler_id": player_id}


static func state(player_id: String, sites: Array) -> Dictionary:
	return {"typ": FAHRT_STAND, "spieler_id": player_id, "anlagen": sites}
