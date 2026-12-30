class_name StoreSale
extends RefCounted
## Selling furniture from the own storage at the till of the furniture store, with nothing in
## the hands: one piece after the other can be chosen.

var chosen := 0


## The piece {teil, farbe, name} that can be sold at [param target]; {} if none.
func offer(shop: StoreView, target: Dictionary, state: ClientState) -> Dictionary:
	if str(shop.kind["id"]) != ShopRules.FURNITURE or target.get("art", "") != StoreAim.TILL:
		return {}
	if not shop.load_of(state.player_id).is_empty():
		return {}
	var stored: Array = state.storage.filter(
		func(p: Dictionary) -> bool: return int(p.get("anzahl", 0)) > 0
	)
	if stored.is_empty():
		return {}
	var p: Dictionary = stored[posmod(chosen, stored.size())]
	var w: Dictionary = shop.wares.get(str(p["teil"]), {})
	return {"teil": p["teil"], "farbe": p["farbe"], "name": str(w.get("name", p["teil"]))}


func sell(client: GameClient, piece: Dictionary) -> void:
	var sale := {"art": "lager_verkaufen", "teil": piece["teil"], "farbe": piece["farbe"]}
	client.request(
		func(id: int, player: String) -> Dictionary: return HomeMessage.change(id, player, sale)
	)
