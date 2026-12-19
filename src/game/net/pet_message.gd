class_name PetMessage
extends RefCounted
## Message for everything done with own pets ([PetDesk]): adopt, rename, give away, take along,
## leave at home, pet and feed. The server answers with `geld_geaendert` (adoption) and a
## `zustand` carrying the section `tiere`; others see the pet along with the next `profil`.

const TIER_HANDELN := "tier_handeln"
## The phone app (NivOS "Haustiere"): fetch all own pets, change one (feed, rename, where it is).
const HAUSTIER_HOLEN := "haustier_holen"
const HAUSTIER_AENDERN := "haustier_aendern"
## Answer and event: all own pets as the app shows them ([method PetRules.phone]).
const HAUSTIER_STAND := "haustier_stand"
## Actions the app may ask for; petting stays in the game.
const PHONE_ACTIONS: Array[String] = ["fuettern", "umbenennen", "aufenthalt"]

const REQUESTS: Array[String] = [TIER_HANDELN, HAUSTIER_HOLEN, HAUSTIER_AENDERN]

const FIELDS: Dictionary = {
	TIER_HANDELN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"aktion": GameMessage.Kind.TEXT,
		"tier": GameMessage.Kind.TEXT,
	},
	HAUSTIER_HOLEN: {"anfrage_id": GameMessage.Kind.WHOLE, "spieler_id": GameMessage.Kind.TEXT},
	HAUSTIER_AENDERN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"tier": GameMessage.Kind.TEXT,
		"aktion": GameMessage.Kind.TEXT,
	},
	HAUSTIER_STAND: {"spieler_id": GameMessage.Kind.TEXT, "tiere": GameMessage.Kind.MAP},
}
const OPTIONAL: Dictionary = {
	TIER_HANDELN:
	{
		"art": GameMessage.Kind.TEXT,
		"name": GameMessage.Kind.TEXT,
		"fell": GameMessage.Kind.WHOLE,
		"gegenstand": GameMessage.Kind.TEXT,
	},
	HAUSTIER_AENDERN: {"wert": GameMessage.Kind.TEXT},
	HAUSTIER_STAND: {"anfrage_id": GameMessage.Kind.WHOLE},
}
## Fields of [constant OPTIONAL] that go into the wish for the rules.
const WISH_KEYS: Array[String] = ["art", "name", "fell", "gegenstand"]


## Request [param action] on pet [param pet] ("" for an adoption) with [param wish]
## ({art, name, fell} or {name} or {gegenstand}).
static func act(
	request_id: int, player_id: String, action: String, pet: String, wish: Dictionary = {}
) -> Dictionary:
	var out := {
		"typ": TIER_HANDELN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"aktion": action,
		"tier": pet,
	}
	for key: String in WISH_KEYS:
		if wish.has(key):
			out[key] = wish[key]
	return out


## Phone: fetch all own pets (answered with `haustier_stand`).
static func fetch(request_id: int, player_id: String) -> Dictionary:
	return {"typ": HAUSTIER_HOLEN, "anfrage_id": request_id, "spieler_id": player_id}


## Phone: [param action] (`fuettern`, `umbenennen`, `aufenthalt`) on [param pet] with
## [param value] (item, new name, `daheim` / `dabei`).
static func change(
	request_id: int, player_id: String, pet: String, action: String, value: String = ""
) -> Dictionary:
	var out := {
		"typ": HAUSTIER_AENDERN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"tier": pet,
		"aktion": action,
	}
	if not value.is_empty():
		out["wert"] = value
	return out


## The pets of [param player_id] as the app shows them.
static func stand(player_id: String, pets: Dictionary) -> Dictionary:
	return {"typ": HAUSTIER_STAND, "spieler_id": player_id, "tiere": pets}
