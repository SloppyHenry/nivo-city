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
	game.host = world.get_node_or_null("GameHost") as GameHost
	game.client = world.get_node_or_null("GameClient") as GameClient
	if GameContext.net_mode != GameContext.Net.NONE:
		game.net = NetSession.new()
		game.net.name = "NetSession"
		game.net.setup(game, game.host, world.get_node("GameClient") as GameClient)
		game.add_child(game.net)
	_show_status_in_play(build, world.get_node("Hud/StatusLine") as StatusLine)
	if GameContext.open_new_map:
		GameContext.open_new_map = false
		build.maps.open()
		build.maps.menu.call(&"_on_new")
	if not GameContext.play_only:
		return game
	build.dock.visible = false
	game.start_when_ready(world.get_node("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife)
	return game


## Die HUD-Zeile gehört zum Spielen; beim Bauen ist sie ausgeblendet.
static func _show_status_in_play(build: BuildMode, status: StatusLine) -> void:
	var follow := func(mode: BuildSwitch.Mode) -> void:
		status.visible = mode == BuildSwitch.Mode.SPIELEN
	build.mode_changed.connect(follow)
	follow.call(build.mode)
