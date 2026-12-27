class_name GameBoot
extends RefCounted
## Attaches the [GameSession] to the world and carries out the start from [GameContext]:
## play mode (new game, load game) or the "New map" dialog.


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
		game.net.setup(game, world.get_node("GameClient") as GameClient)
		game.add_child(game.net)
	elif game.client != null:
		var recall := SoloRecall.new(game.place.bind(true))
		game.client.corrected.connect(func(spot: Dictionary) -> void: recall.refused(spot))
	_show_status_in_play(build, world.get_node("Hud/HudView") as HudView)
	if GameContext.open_new_map:
		GameContext.open_new_map = false
		build.maps.open()
		build.maps.menu.call(&"_on_new")
	elif GameContext.ask_map_start and not GameContext.play_only:
		GameContext.ask_map_start = false
		build.maps.ask_start()
	if not GameContext.play_only:
		return game
	build.dock.visible = false
	game.start_when_ready(world.get_node("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife)
	return game


## The HUD belongs to playing; it is hidden while building.
static func _show_status_in_play(build: BuildMode, status: HudView) -> void:
	var follow := func(mode: BuildSwitch.Mode) -> void:
		status.visible = mode == BuildSwitch.Mode.SPIELEN
	build.mode_changed.connect(follow)
	follow.call(build.mode)
