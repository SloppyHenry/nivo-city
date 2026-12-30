class_name StoreSetup
extends RefCounted
## Puts shopping into the game world: the shops one walks through ([StoreUse]) and the order
## card at counters and vending machines ([ShopOrder]).

## Node of the pet panel in the HUD, opened by the adoption dock.
const PET_PANEL := ^"Tierpanel"


## Wires both to [param spot] and the interiors of [param world]; returns the order card.
static func attach(world: Node, client: GameClient, spot: ShopSpot) -> ShopOrder:
	var hud := world.get_node("Hud") as CanvasLayer
	var adopt := func() -> void:
		var panel := hud.get_node_or_null(PET_PANEL)
		if panel != null and panel.has_method(&"open"):
			panel.call(&"open")
	var order := ShopOrder.new()
	order.name = "Bestellkarte"
	order.spot = spot
	order.adoption_requested.connect(adopt)
	world.add_child(order)
	hud.add_child(order.card)
	hud.add_child(order.prompt)
	client.taxi_answered.connect(order.take)
	client.state_changed.connect(order.show_state)
	client.rejected.connect(order.refuse)
	var interiors := world.get_node_or_null("InteriorGame") as InteriorGame
	if interiors != null and StoreRules.available():
		_add_use(world, client, spot, interiors).adoption_requested.connect(adopt)
	return order


static func _add_use(
	world: Node, client: GameClient, spot: ShopSpot, interiors: InteriorGame
) -> StoreUse:
	var use := StoreUse.new()
	use.name = "Einkaufen"
	use.rooms = StoreRooms.new(spot.map, interiors.streamer, spot.priced)
	use.client = client
	use.modes = spot.modes
	use.sounds = spot.sounds
	use.others = interiors.others
	world.add_child(use)
	var hud := world.get_node("Hud")
	hud.add_child(use.tag)
	for p: ActionPrompt in use.prompts:
		hud.add_child(p)
	client.taxi_answered.connect(use.take)
	client.rejected.connect(use.refuse)
	return use
