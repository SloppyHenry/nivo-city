class_name ShopSetup
extends RefCounted
## Puts the shops into the game world: signs and vending machines ([ShopWorld]), the
## place of the player among them ([ShopSpot]), the pins on the maps and the same
## [ShopMap] for a local server, so client and server name the same shops.


## Creates everything for the city in [param world]; null without buildings or library.
static func attach(world: Node, client: GameClient) -> ShopSpot:
	var scene := world.get_node_or_null("PixelViewport/SubViewport/Scene3D") as Node3D
	var city := scene.get_node_or_null("Buildings") as CityBuildings if scene != null else null
	if city == null or not ShopRules.available():
		return null
	var map := ShopMap.of(PartyShip.with_ships(city.placements))
	StreetSeats.add_to(map.venues, scene.get_node_or_null("CityLife") as CityLife, true)
	var view := ShopWorld.new()
	view.name = "Laeden"
	scene.add_child(view)
	view.build(map, ShopRules.catalog())
	var spot := ShopSpot.new()
	spot.name = "Laden"
	world.add_child(spot)
	var modes := world.get_node("PlayerModeSwitch") as PlayerModeSwitch
	spot.setup(map, modes, client)
	var minimap := world.get_node_or_null("Hud/Minimap") as Minimap
	if minimap != null:
		minimap.add_places(MapPins.shops(map))
	var host := world.get_node_or_null("GameHost") as GameHost
	if host != null:
		host.share_shops(map)
	return spot
