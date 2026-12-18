class_name ShopMessage
extends RefCounted
## Message for buying in a shop or at a vending machine of the city ([ShopMap]). The server
## answers with `geld_geaendert`, `leben_geaendert`, a changed `profil` for clothes and the
## hairdresser, and a `zustand`; a refusal comes as `fehler` with code [constant ShopDesk.ERR_SHOP].

const LADEN_KAUFEN := "laden_kaufen"

const REQUESTS: Array[String] = [LADEN_KAUFEN]

const FIELDS: Dictionary = {
	LADEN_KAUFEN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"laden": GameMessage.Kind.TEXT,
		"ware": GameMessage.Kind.TEXT,
		"menge": GameMessage.Kind.WHOLE,
	},
}


## Request to buy [param count] of [param ware] in shop [param shop_id].
static func buy(
	request_id: int, player_id: String, shop_id: String, ware: String, count: int
) -> Dictionary:
	return {
		"typ": LADEN_KAUFEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"laden": shop_id,
		"ware": ware,
		"menge": count,
	}
