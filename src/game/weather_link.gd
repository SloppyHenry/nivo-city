class_name WeatherLink
extends RefCounted
## Hands the weather view ([WeatherView]) the game clock and the server's weather
## settings: on the host its own clock, on guests the synced server time.


static func share(game: GameSession) -> void:
	if game.client == null:
		return
	ClockHands.hours = func() -> float:
		if not is_instance_valid(game):
			return ClockHands.RESTING
		return SaveGame.clock_hours(game.client.state.clock_seconds, game.client.state.day)
	for node: Node in game.get_tree().get_nodes_in_group(WeatherView.GROUP):
		var view := node as WeatherView
		if view.clock.is_valid():
			continue
		if game.host != null and game.net == null:
			view.clock = game.host.clock_seconds
		elif game.client.server_time.known:
			view.clock = func() -> float: return game.client.server_time.seconds
		else:
			continue
		view.settings = func() -> Dictionary: return game.client.state.weather
