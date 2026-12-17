class_name HomeMessage
extends RefCounted
## Messages for apartment furnishing and live sync between server and clients.

const WOHNUNG_HOLEN := "wohnung_holen"
const WOHNUNG_AENDERN := "wohnung_aendern"
const WOHNUNG_STAND := "wohnung_stand"
## Buy, own use, rent out, sell an apartment of any building ([FlatDesk]).
const WOHNUNG_HANDELN := "wohnung_handeln"
## Who owns which apartment of a house, and its answer.
const HAUS_HOLEN := "haus_holen"
const HAUS_STAND := "haus_stand"
## Property market of the phone: all buildings ("haus" empty) or the apartments of one.
const IMMOBILIEN_HOLEN := "immobilien_holen"
const IMMOBILIEN := "immobilien"

const REQUESTS: Array[String] = [
	WOHNUNG_HOLEN, WOHNUNG_AENDERN, WOHNUNG_HANDELN, HAUS_HOLEN, IMMOBILIEN_HOLEN
]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT
const M := GameMessage.Kind.MAP
const L := GameMessage.Kind.LIST

const FIELDS: Dictionary = {
	WOHNUNG_HOLEN: {"anfrage_id": W, "spieler_id": T, "besitzer": T},
	WOHNUNG_AENDERN: {"anfrage_id": W, "spieler_id": T, "aktion": M},
	WOHNUNG_STAND: {"spieler_id": T, "besitzer": T, "stand": M},
	WOHNUNG_HANDELN: {"anfrage_id": W, "spieler_id": T, "aktion": T, "adresse": T},
	HAUS_HOLEN: {"anfrage_id": W, "spieler_id": T, "haus": T},
	HAUS_STAND: {"spieler_id": T, "haus": T, "wohnungen": M},
	IMMOBILIEN_HOLEN: {"anfrage_id": W, "spieler_id": T, "haus": T},
	IMMOBILIEN: {"spieler_id": T, "haus": T, "liste": L},
}
const OPTIONAL: Dictionary = {
	WOHNUNG_HOLEN: {"typ_wunsch": T},
	WOHNUNG_AENDERN: {"typ_wunsch": T},
	WOHNUNG_STAND: {"anfrage_id": W},
	HAUS_STAND: {"anfrage_id": W},
	IMMOBILIEN: {"anfrage_id": W},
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


static func flat_action(
	request_id: int, player_id: String, action: String, address: String
) -> Dictionary:
	return {
		"typ": WOHNUNG_HANDELN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"aktion": action,
		"adresse": address,
	}


static func house(request_id: int, player_id: String, house_id: String) -> Dictionary:
	return {"typ": HAUS_HOLEN, "anfrage_id": request_id, "spieler_id": player_id, "haus": house_id}
