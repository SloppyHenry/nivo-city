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

## Furniture trade of the phone: catalog of the online way with the own storage, and its
## answer. Buying and selling go through [constant WOHNUNG_AENDERN] (`kaufen`,
## `lager_verkaufen`).
const MOEBEL_KATALOG_HOLEN := "moebel_katalog_holen"
const MOEBEL_KATALOG := "moebel_katalog"
## The player's apartments for the furnishing app, and its answer.
const WOHNUNGEN_HOLEN := "wohnungen_holen"
const WOHNUNGEN_LISTE := "wohnungen_liste"
## Dry run of one furnishing action on the own apartment and storage (nothing changes), and
## its answer `{fehler, kosten, erstattung}`: the same Rust check as the editor's preview.
const WOHNUNG_PRUEFEN := "wohnung_pruefen"
const WOHNUNG_PRUEFUNG := "wohnung_pruefung"

## Using a piece of furniture in a home ([HomeUseDesk]); `sender` chooses the radio station
## instead. Answer [constant MOEBEL_GENUTZT] `{besitzer, uid, wirkung, text}` to the user.
const MOEBEL_NUTZEN := "moebel_nutzen"
const MOEBEL_GENUTZT := "moebel_genutzt"

## Visits ([HomeVisitDesk]): `aktion` klingeln / einlassen / recht / bewerten, and the news
## [constant BESUCH_STAND] `{besuch: {besitzer, besitzer_name, haus, ergebnis, besucher,
## besucher_name, recht}}` to visitor and owner.
const BESUCH := "besuch"
const BESUCH_STAND := "besuch_stand"

const REQUESTS: Array[String] = [
	WOHNUNG_HOLEN,
	WOHNUNG_AENDERN,
	WOHNUNG_HANDELN,
	HAUS_HOLEN,
	IMMOBILIEN_HOLEN,
	MOEBEL_KATALOG_HOLEN,
	WOHNUNGEN_HOLEN,
	WOHNUNG_PRUEFEN,
	MOEBEL_NUTZEN,
	BESUCH,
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
	MOEBEL_KATALOG_HOLEN: {"anfrage_id": W, "spieler_id": T},
	MOEBEL_KATALOG: {"spieler_id": T, "katalog": M},
	WOHNUNGEN_HOLEN: {"anfrage_id": W, "spieler_id": T},
	WOHNUNGEN_LISTE: {"spieler_id": T, "liste": L},
	WOHNUNG_PRUEFEN: {"anfrage_id": W, "spieler_id": T, "aktion": M},
	WOHNUNG_PRUEFUNG: {"spieler_id": T, "ergebnis": M},
	MOEBEL_NUTZEN: {"anfrage_id": W, "spieler_id": T, "besitzer": T, "uid": T},
	BESUCH: {"anfrage_id": W, "spieler_id": T, "aktion": T},
	BESUCH_STAND: {"spieler_id": T, "besuch": M},
	MOEBEL_GENUTZT: {"spieler_id": T, "besitzer": T, "uid": T, "wirkung": T, "text": T},
}
const OPTIONAL: Dictionary = {
	# `adresse`: a bought apartment of the owner ("" or missing = the home they live in).
	WOHNUNG_HOLEN: {"typ_wunsch": T, "adresse": T},
	WOHNUNG_AENDERN: {"typ_wunsch": T, "adresse": T},
	WOHNUNG_PRUEFEN: {"adresse": T},
	# `lager`: the furniture storage, only to the owner.
	# `neue_raeume` {moebel, geld}: the house got new rooms since the owner was here last.
	# `ziele`: goals reached by this change; `stand.wohnwert`: home value with parts and tips.
	WOHNUNG_STAND: {"anfrage_id": W, "lager": L, "adresse": T, "ziele": L, "neue_raeume": M},
	# `schloss` {zu: [address], bis}: doors locked for this player ([DoorDesk]); only with locks.
	HAUS_STAND: {"anfrage_id": W, "schloss": M},
	IMMOBILIEN: {"anfrage_id": W},
	MOEBEL_KATALOG: {"anfrage_id": W},
	WOHNUNGEN_LISTE: {"anfrage_id": W},
	WOHNUNG_PRUEFUNG: {"anfrage_id": W},
	# `teil`: one control of the piece (a door, a hob plate) instead of the piece itself.
	MOEBEL_NUTZEN: {"adresse": T, "sender": T, "teil": T},
	MOEBEL_GENUTZT: {"anfrage_id": W},
	BESUCH: {"besitzer": T, "besucher": T, "wert": T, "haus": T},
	BESUCH_STAND: {"anfrage_id": W},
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


static func use_piece(
	request_id: int, player_id: String, owner_id: String, uid: String, station: String = ""
) -> Dictionary:
	var out := {
		"typ": MOEBEL_NUTZEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"besitzer": owner_id,
		"uid": uid,
	}
	if not station.is_empty():
		out["sender"] = station
	return out


## Presses control [param part] of piece [param uid] ([HomeParts]).
static func use_part(
	request_id: int, player_id: String, owner_id: String, uid: String, part: String
) -> Dictionary:
	var out := use_piece(request_id, player_id, owner_id, uid)
	if not part.is_empty():
		out["teil"] = part
	return out


static func used(
	to_player: String, owner_id: String, uid: String, effect: String, text: String
) -> Dictionary:
	return {
		"typ": MOEBEL_GENUTZT,
		"spieler_id": to_player,
		"besitzer": owner_id,
		"uid": uid,
		"wirkung": effect,
		"text": text,
	}


static func visit(
	request_id: int, player_id: String, action: String, fields: Dictionary = {}
) -> Dictionary:
	var out := {"typ": BESUCH, "anfrage_id": request_id, "spieler_id": player_id, "aktion": action}
	out.merge(fields)
	return out


static func visit_state(to_player: String, visit_info: Dictionary) -> Dictionary:
	return {"typ": BESUCH_STAND, "spieler_id": to_player, "besuch": visit_info}
