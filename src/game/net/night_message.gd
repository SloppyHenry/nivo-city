class_name NightMessage
extends RefCounted
## Messages of the pubs and clubs: a player takes a stand (a seat, a spot on the dance floor,
## a pool table …) or leaves it, and everybody learns who is where ([NightDesk]).

## `platz` -1 leaves the own stand; with an empty `haus` it only asks for the state.
const NACHT_NUTZEN := "nacht_nutzen"
## `belegt`: {house id: {stand: player id}}; `trinkt`: the player who has just been served,
## `was`: with what (ware id).
const NACHT_STAND := "nacht_stand"

const REQUESTS: Array[String] = [NACHT_NUTZEN]

const FIELDS: Dictionary = {
	NACHT_NUTZEN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"haus": GameMessage.Kind.TEXT,
		"platz": GameMessage.Kind.WHOLE,
	},
	NACHT_STAND:
	{
		"spieler_id": GameMessage.Kind.TEXT,
		"belegt": GameMessage.Kind.MAP,
		"trinkt": GameMessage.Kind.TEXT,
		"was": GameMessage.Kind.TEXT,
	},
}


## Fields of the night life's messages, those of the desks ([StageMessage]) among them.
static func fields_of(type: String) -> Dictionary:
	return FIELDS.get(type, StageMessage.FIELDS.get(type, {}))


static func use(request_id: int, player_id: String, house: String, stand: int) -> Dictionary:
	return {
		"typ": NACHT_NUTZEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"haus": house,
		"platz": stand,
	}


static func state(player_id: String, taken: Dictionary, drinks := "", ware := "") -> Dictionary:
	return {
		"typ": NACHT_STAND, "spieler_id": player_id, "belegt": taken, "trinkt": drinks, "was": ware
	}
