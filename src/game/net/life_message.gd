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
const GERAET_AENDERN := "geraet_aendern"
## From a companion app only: whether it is in the foreground.
const HANDY_STATUS := "handy_status"
const HANDY_ZEIGEN := "handy_zeigen"
## NPC orders, item actions and mini-games (docs/concepts/INVENTORY_JOBS.md).
const NPC_AUFTRAG := "npc_auftrag"
const MINISPIEL := "minispiel"
const GEGENSTAND_AKTION := "gegenstand_aktion"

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
	GERAET_AENDERN: {"anfrage_id": W, "spieler_id": T, "aktion": T, "geraet": T, "huelle": T},
	HANDY_STATUS: {"anfrage_id": W, "spieler_id": T, "offen": W},
	HANDY_ZEIGEN: {"spieler_id": T, "id": T, "offen": W, "handy": M},
	NPC_AUFTRAG: {"anfrage_id": W, "spieler_id": T, "aktion": T, "auftrag": T},
	GEGENSTAND_AKTION:
	{"anfrage_id": W, "spieler_id": T, "aktion": T, "gegenstand": T, "anzahl": W},
	MINISPIEL:
	{
		"anfrage_id": W,
		"spieler_id": T,
		"aktion": T,
		"spiel": T,
		"antworten": GameMessage.Kind.LIST,
	},
	PhoneMessage.APP_AENDERN: {"anfrage_id": W, "spieler_id": T, "app": T, "installieren": W},
	PhoneMessage.NACHRICHT_SENDEN: {"anfrage_id": W, "spieler_id": T, "an": T, "text": T},
	PhoneMessage.POST_GELESEN: {"anfrage_id": W, "spieler_id": T, "mit": T},
	PhoneMessage.SPIELER_LISTE: {"anfrage_id": W, "spieler_id": T},
	PhoneMessage.NACHRICHT_NEU: {"spieler_id": T, "nachricht": M},
	PhoneMessage.POST_STAND: {"spieler_id": T, "post": M},
	PhoneMessage.ANGEBOT: {"spieler_id": T, "apps": GameMessage.Kind.LIST},
	PhoneMessage.SPIELER: {"spieler_id": T, "anfrage_id": W, "liste": GameMessage.Kind.LIST},
	MarketMessage.MARKT_HOLEN: {"anfrage_id": W, "spieler_id": T},
	MarketMessage.AUFTRAG_EINSTELLEN:
	{"anfrage_id": W, "spieler_id": T, "titel": T, "text": T, "art": T, "lohn": W, "tage": W},
	MarketMessage.AUFTRAG_AENDERN: {"anfrage_id": W, "spieler_id": T, "auftrag": T, "aktion": T},
	MarketMessage.MARKT_STAND: {"spieler_id": T, "auftraege": GameMessage.Kind.LIST},
}
const OPTIONAL: Dictionary = {
	LEBEN_GEAENDERT: {"anfrage_id": W},
	HANDY_GEAENDERT: {"anfrage_id": W},
	MarketMessage.MARKT_STAND: {"anfrage_id": W},
}


static func start_shift(request_id: int, player_id: String, job: String) -> Dictionary:
	return {"typ": SCHICHT_STARTEN, "anfrage_id": request_id, "spieler_id": player_id, "job": job}


## [param action] "annehmen" (with [param order]), "abgeben" or "abbrechen".
static func npc_order(
	request_id: int, player_id: String, action: String, order: String = ""
) -> Dictionary:
	return {
		"typ": NPC_AUFTRAG,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"aktion": action,
		"auftrag": order,
	}


## [param action] "wegwerfen" or "verkaufen" for [param count] pieces of [param item].
static func item_action(
	request_id: int, player_id: String, action: String, item: String, count: int = 1
) -> Dictionary:
	return {
		"typ": GEGENSTAND_AKTION,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"aktion": action,
		"gegenstand": item,
		"anzahl": count,
	}


## [param action] "starten" or "beenden" with the served orders [param served].
static func minigame(
	request_id: int, player_id: String, action: String, game: String, served: Array = []
) -> Dictionary:
	return {
		"typ": MINISPIEL,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"aktion": action,
		"spiel": game,
		"antworten": served,
	}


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


## [param action] "waehlen" uses the phone [param device]; "huelle" puts [param case] on it
## ("" takes the case off).
static func device(
	request_id: int, player_id: String, action: String, device_id: String, case: String = ""
) -> Dictionary:
	return {
		"typ": GERAET_AENDERN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"aktion": action,
		"geraet": device_id,
		"huelle": case,
	}


static func phone_status(request_id: int, player_id: String, open: bool) -> Dictionary:
	return {
		"typ": HANDY_STATUS, "anfrage_id": request_id, "spieler_id": player_id, "offen": int(open)
	}


## Tells [param to] whether player [param other] has the phone out and how it looks.
static func phone_shown(to: String, other: String, open: bool, look: Dictionary) -> Dictionary:
	return {
		"typ": HANDY_ZEIGEN,
		"spieler_id": to,
		"id": other,
		"offen": int(open),
		"handy": look.duplicate(true),
	}
