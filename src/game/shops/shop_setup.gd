class_name ShopSetup
extends RefCounted
## Puts the shops into the game world: signs and vending machines ([ShopWorld]), the
## interaction at the doors ([ShopSpot]), the diamonds on the navigation map and the same
## [ShopMap] for a local server, so client and server name the same shops.


## Creates everything for the city in [param world]; null without buildings or library.
static func attach(world: Node, client: GameClient) -> ShopSpot:
	var scene := world.get_node_or_null("PixelViewport/SubViewport/Scene3D") as Node3D
	var city := scene.get_node_or_null("Buildings") as CityBuildings if scene != null else null
	if city == null or not ShopRules.available():
		return null
	var map := ShopMap.of(PartyShip.with_ships(city.placements))
	var view := ShopWorld.new()
	view.name = "Laeden"
	scene.add_child(view)
	view.build(map, ShopRules.catalog())
	var spot := ShopSpot.new()
	spot.name = "Laden"
	world.add_child(spot)
	var modes := world.get_node("PlayerModeSwitch") as PlayerModeSwitch
	spot.setup(map, modes, world.get_node("Hud") as CanvasLayer, client)
	var navi := world.get_node_or_null("Hud/NaviMap") as NaviMap
	if navi != null:
		ShopMapLayer.attach(navi, map)
	var host := world.get_node_or_null("GameHost") as GameHost
	if host != null:
		host.share_shops(map)
	return spot
