class_name PetMessage
extends RefCounted
## Message for everything done with own pets ([PetDesk]): adopt, rename, give away, take along,
## leave at home, pet and feed. The server answers with `geld_geaendert` (adoption) and a
## `zustand` carrying the section `tiere`; others see the pet along with the next `profil`.

const TIER_HANDELN := "tier_handeln"

const REQUESTS: Array[String] = [TIER_HANDELN]

const FIELDS: Dictionary = {
	TIER_HANDELN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"aktion": GameMessage.Kind.TEXT,
		"tier": GameMessage.Kind.TEXT,
	},
}
const OPTIONAL: Dictionary = {
	TIER_HANDELN:
	{
		"art": GameMessage.Kind.TEXT,
		"name": GameMessage.Kind.TEXT,
		"fell": GameMessage.Kind.WHOLE,
		"gegenstand": GameMessage.Kind.TEXT,
	},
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
