class_name HomeMessage
extends RefCounted
## Messages for apartment furnishing and live sync between server and clients.

const WOHNUNG_HOLEN := "wohnung_holen"
const WOHNUNG_AENDERN := "wohnung_aendern"
const WOHNUNG_STAND := "wohnung_stand"

const REQUESTS: Array[String] = [WOHNUNG_HOLEN, WOHNUNG_AENDERN]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT
const M := GameMessage.Kind.MAP

const FIELDS: Dictionary = {
	WOHNUNG_HOLEN: {"anfrage_id": W, "spieler_id": T, "besitzer": T},
	WOHNUNG_AENDERN: {"anfrage_id": W, "spieler_id": T, "aktion": M},
	WOHNUNG_STAND: {"spieler_id": T, "besitzer": T, "stand": M},
}
const OPTIONAL: Dictionary = {
	WOHNUNG_HOLEN: {"typ_wunsch": T},
	WOHNUNG_AENDERN: {"typ_wunsch": T},
	WOHNUNG_STAND: {"anfrage_id": W},
}


static func fetch(
	request_id: int, player_id: String, owner_id: String, model_key: String = ""
) -> Dictionary:
	var out := {
		"typ": WOHNUNG_HOLEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"besitzer": owner_id,
	}
	if not model_key.is_empty():
		out["typ_wunsch"] = model_key
	return out


static func change(
	request_id: int, player_id: String, action: Dictionary, model_key: String = ""
) -> Dictionary:
	var out := {
		"typ": WOHNUNG_AENDERN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"aktion": action,
	}
	if not model_key.is_empty():
		out["typ_wunsch"] = model_key
	return out


static func state(to_player: String, owner_id: String, stand: Dictionary) -> Dictionary:
	return {
		"typ": WOHNUNG_STAND,
		"spieler_id": to_player,
		"besitzer": owner_id,
		"stand": stand.duplicate(true),
	}
