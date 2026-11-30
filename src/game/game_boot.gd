class_name GameBoot
extends RefCounted
## Hängt die [GameSession] an die Welt und führt den Start aus [GameContext] aus:
## Spielmodus (Neues Spiel, Spiel laden) oder Dialog „Neue Karte“.


## [param parts] = [DriveController, PlayerModeSwitch, DebugCamera, SubViewport].
static func attach(build: BuildMode, world: Node, parts: Array) -> GameSession:
	var game := GameSession.new()
	game.name = "GameSession"
	world.add_child(game)
	game.setup(build, parts[0], parts[1], parts[2], parts[3])
	game.host = world.get_node("GameHost") as GameHost
	if GameContext.open_new_map:
		GameContext.open_new_map = false
		build.maps.open()
		build.maps.menu.call(&"_on_new")
	if not GameContext.play_only:
		return game
	build.dock.visible = false
	game.start_when_ready(world.get_node("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife)
	return game
