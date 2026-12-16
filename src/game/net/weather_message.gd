class_name WeatherMessage
extends RefCounted
## Message to change the world's weather (host / single player only).
## `wetter` = settings without the manual part ([WeatherSettings]);
## optional `manuell` = {lage, stunden}: lage "" ends a manual situation,
## stunden <= 0 keeps it until revoked.

const WETTER_SETZEN := "wetter_setzen"

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT
const M := GameMessage.Kind.MAP

const FIELDS: Dictionary = {
	WETTER_SETZEN: {"anfrage_id": W, "spieler_id": T, "wetter": M},
}
const OPTIONAL: Dictionary = {
	WETTER_SETZEN: {"manuell": M},
}


static func change(
	request_id: int, player_id: String, settings: Dictionary, manual: Dictionary = {}
) -> Dictionary:
	var out := {
		"typ": WETTER_SETZEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"wetter": settings,
	}
	if not manual.is_empty():
		out["manuell"] = manual
	return out
