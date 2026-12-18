class_name ShopMessage
extends RefCounted
## Message for buying in a shop or at a vending machine of the city ([ShopMap]). The server
## answers with `geld_geaendert`, `leben_geaendert`, a changed `profil` for clothes and the
## hairdresser, and a `zustand`; a refusal comes as `fehler` with code [constant ShopDesk.ERR_SHOP].

const LADEN_KAUFEN := "laden_kaufen"
## The phone asks for the shops and vending machines of the city (to find and navigate to
## them); the answer `laeden` goes only to the asking app.
const LAEDEN_HOLEN := "laeden_holen"
const LAEDEN := "laeden"

const REQUESTS: Array[String] = [LADEN_KAUFEN, LAEDEN_HOLEN]
const PRIVATE: Array[String] = [LAEDEN]

const FIELDS: Dictionary = {
	LADEN_KAUFEN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"laden": GameMessage.Kind.TEXT,
		"ware": GameMessage.Kind.TEXT,
		"menge": GameMessage.Kind.WHOLE,
	},
	LAEDEN_HOLEN: {"anfrage_id": GameMessage.Kind.WHOLE, "spieler_id": GameMessage.Kind.TEXT},
	LAEDEN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"laeden": GameMessage.Kind.MAP,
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


## Request for the shops of the city.
static func fetch(request_id: int, player_id: String) -> Dictionary:
	return {"typ": LAEDEN_HOLEN, "anfrage_id": request_id, "spieler_id": player_id}


## Answer to [param request]: [param shops] is {an, preis_prozent, orte, arten}.
static func listing(request: Dictionary, shops: Dictionary) -> Dictionary:
	return {
		"typ": LAEDEN,
		"anfrage_id": int(request["anfrage_id"]),
		"spieler_id": str(request["spieler_id"]),
		"laeden": shops,
	}
