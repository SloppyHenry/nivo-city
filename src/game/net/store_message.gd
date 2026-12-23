class_name StoreMessage
extends RefCounted
## Messages of the shops one walks through ([StoreDesk]): what the player does with the goods,
## what everybody near the shop sees, and what just happened at the till or at the door.
## A refusal comes as `fehler` with code [constant ShopDesk.ERR_SHOP].

## `aktion` is one of [constant ACTIONS]; `ziel` the compartment, till or fitting room, `ware`
## the item for `zurueck`.
const LADEN_AKTION := "laden_aktion"
## `stand`: {fehlt: [[compartment, missing]], kunden: {player: {korb, stuecke: [[compartment,
## scanned]], kasse, kabine}}}.
const LADEN_STAND := "laden_stand"
## `was`: `bezahlt` (with `summe`) or `alarm`, by player `wer`.
const LADEN_EREIGNIS := "laden_ereignis"

const PAID := "bezahlt"
const ALARM := "alarm"
const ACTIONS: Array[String] = [
	"ansehen",
	"korb",
	"nehmen",
	"zurueck",
	"auflegen",
	"scannen",
	"einpacken",
	"bezahlen",
	"kabine",
	"anziehen",
]

const REQUESTS: Array[String] = [LADEN_AKTION]
const ANSWERS: Array[String] = [LADEN_STAND, LADEN_EREIGNIS]

const FIELDS: Dictionary = {
	LADEN_AKTION:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"laden": GameMessage.Kind.TEXT,
		"aktion": GameMessage.Kind.TEXT,
		"ziel": GameMessage.Kind.WHOLE,
		"ware": GameMessage.Kind.TEXT,
	},
	LADEN_STAND:
	{
		"spieler_id": GameMessage.Kind.TEXT,
		"laden": GameMessage.Kind.TEXT,
		"stand": GameMessage.Kind.MAP,
	},
	LADEN_EREIGNIS:
	{
		"spieler_id": GameMessage.Kind.TEXT,
		"laden": GameMessage.Kind.TEXT,
		"wer": GameMessage.Kind.TEXT,
		"was": GameMessage.Kind.TEXT,
		"summe": GameMessage.Kind.WHOLE,
	},
}


## Request of [param player_id] in shop [param shop_id].
static func act(
	request_id: int, player_id: String, shop_id: String, action: String, target := -1, ware := ""
) -> Dictionary:
	return {
		"typ": LADEN_AKTION,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"laden": shop_id,
		"aktion": action,
		"ziel": target,
		"ware": ware,
	}


static func state(player_id: String, shop_id: String, view: Dictionary) -> Dictionary:
	return {"typ": LADEN_STAND, "spieler_id": player_id, "laden": shop_id, "stand": view}


static func event(
	player_id: String, shop_id: String, who: String, what: String, total := 0
) -> Dictionary:
	return {
		"typ": LADEN_EREIGNIS,
		"spieler_id": player_id,
		"laden": shop_id,
		"wer": who,
		"was": what,
		"summe": total,
	}
