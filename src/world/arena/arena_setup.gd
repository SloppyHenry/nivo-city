class_name ArenaSetup
extends RefCounted
## Puts the concert arenas of the map into the game world.


static func attach(world: Node, client: GameClient, interiors: InteriorGame) -> void:
	var path := BuildingAssets.path(Arena.MODEL)
	var scene := world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	var life := scene.get_node_or_null("CityLife") as CityLife
	if life == null or not ResourceLoader.exists(path):
		return
	for xf: Transform3D in Arena.spots(life.road.ground_at):
		var hall := ArenaHall.create(xf, path)
		scene.add_child(hall)
		interiors.halls.append(hall)
		interiors.others.halls.append(hall)
		var show := ArenaShow.of(hall)
		show.clock = func() -> float: return client.server_time.seconds
		show.hours = func() -> float:
			return Arena.hours(client.server_time.seconds, client.state.day)
		hall.add_child(show)
