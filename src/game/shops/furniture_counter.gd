class_name FurnitureCounter
extends RefCounted
## The counter of the furniture store: opens [FurnitureShopUi] for a [ShopSpot], sends the
## purchases ([ShopMessage], the server delivers into the furniture storage) and keeps the
## menu up to date with cash and storage.

const DONE_TEXT := "Möbellager: %s"


static func open(spot: ShopSpot, settings: Dictionary) -> FurnitureShopUi:
	var client := spot.client
	var shop_id := str(spot.nearest().get("id", ""))
	var ui := FurnitureShopUi.new()
	ui.open(HomeRules.offers("geschaeft"), client.state.cash, client.state.storage)
	spot.hud.add_child(ui)
	ui.closed.connect(spot.close_menu)
	ui.buy_requested.connect(
		func(teil: String, count: int) -> void:
			client.request(
				func(id: int, player: String) -> Dictionary:
					return ShopMessage.buy(id, player, shop_id, teil, count)
			)
	)
	ui.sell_requested.connect(
		func(teil: String) -> void:
			var sale := {"art": "lager_verkaufen", "teil": teil, "farbe": colour_of(client, teil)}
			client.request(
				func(id: int, player: String) -> Dictionary:
					return HomeMessage.change(id, player, sale)
			)
	)
	var update := func(_a: Variant = null, _b: Variant = null) -> void:
		if is_instance_valid(ui):
			ui.refresh(client.state.cash, client.state.storage)
	var delivered := func(owner: String, _stand: Dictionary) -> void:
		if owner == client.state.player_id and is_instance_valid(ui):
			ui.toast(DONE_TEXT % ui.chosen.get("name", ""), true)
			update.call()
			spot.sounds.play(ShopSounds.TILL)
	client.state_changed.connect(update)
	client.home_received.connect(delivered)
	ui.tree_exited.connect(
		func() -> void:
			client.state_changed.disconnect(update)
			client.home_received.disconnect(delivered)
	)
	spot.freeze(true)
	spot.sounds.play(ShopSounds.BELL)
	if not bool(settings.get("an", true)):
		ui.toast(ShopSettings.CLOSED_TEXT, false)
	return ui


## Colour of a stored piece of [param teil] ("standard" if none is stored).
static func colour_of(client: GameClient, teil: String) -> String:
	for p: Dictionary in client.state.storage:
		if str(p.get("teil", "")) == teil and int(p.get("anzahl", 0)) > 0:
			return str(p.get("farbe", "standard"))
	return "standard"
