class_name ResidentMessage
extends RefCounted
## Talking to a resident of the street ([ResidentDesk]): the game asks for the person
## `bewohner` (`bew:<id>`); the server answers with `bewohner_antwort` (name, what they are
## up to by their day plan, relationship) and the person becomes a contact. With `geschenk`
## (item id) one piece of the inventory is given to them and they like the player more.
## Staff at work ([StaffDesk]) are `dienst:<building>#<number>` and answer in `sprache`.

const BEWOHNER_ANSPRECHEN := "bewohner_ansprechen"
const BEWOHNER_ANTWORT := "bewohner_antwort"
## Small job from the street or its outcome, unasked: `art` (musiker, panne, streit, hund,
## fahrgast, bus_verpasst, polizei), `stand` (angenommen, erledigt, vorbei), what is said,
## money booked, optionally who and where to go.
const BEWOHNER_AUFTRAG := "bewohner_auftrag"

const REQUESTS: Array[String] = [BEWOHNER_ANSPRECHEN]

const FIELDS: Dictionary = {
	BEWOHNER_ANSPRECHEN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"bewohner": GameMessage.Kind.TEXT,
	},
	BEWOHNER_ANTWORT:
	{
		"spieler_id": GameMessage.Kind.TEXT,
		"bewohner": GameMessage.Kind.TEXT,
		"name": GameMessage.Kind.TEXT,
		"tut": GameMessage.Kind.TEXT,
		"beziehung": GameMessage.Kind.WHOLE,
		"wort": GameMessage.Kind.TEXT,
		"neu": GameMessage.Kind.WHOLE,
	},
	BEWOHNER_AUFTRAG:
	{
		"spieler_id": GameMessage.Kind.TEXT,
		"art": GameMessage.Kind.TEXT,
		"stand": GameMessage.Kind.TEXT,
		"text": GameMessage.Kind.TEXT,
		"geld": GameMessage.Kind.WHOLE,
	},
}
const OPTIONAL: Dictionary = {
	BEWOHNER_ANSPRECHEN: {"geschenk": GameMessage.Kind.TEXT, "sprache": GameMessage.Kind.TEXT},
	BEWOHNER_ANTWORT: {"anfrage_id": GameMessage.Kind.WHOLE, "wunsch": GameMessage.Kind.TEXT},
	BEWOHNER_AUFTRAG:
	{
		"bewohner": GameMessage.Kind.TEXT,
		"x": GameMessage.Kind.NUMBER,
		"z": GameMessage.Kind.NUMBER,
	},
}


static func ask(request_id: int, player_id: String, resident: String) -> Dictionary:
	return {
		"typ": BEWOHNER_ANSPRECHEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"bewohner": resident,
	}


## Gives one piece of [param item] from the inventory to [param resident].
static func give(request_id: int, player_id: String, resident: String, item: String) -> Dictionary:
	var out := ask(request_id, player_id, resident)
	out["geschenk"] = item
	return out
