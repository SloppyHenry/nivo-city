class_name NightSetup
extends RefCounted
## Puts the night life into the game world: the people in the pubs and clubs ([NightLife])
## and what the player can do there ([NightUse]).


## [param spot]: the shops of the same world with their map; null without them.
static func attach(world: Node, client: GameClient, spot: ShopSpot) -> NightUse:
	if spot == null or spot.map == null or spot.map.venues.list.is_empty():
		return null
	var scene := world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	var life := NightLife.new()
	life.name = "Nachtleben"
	life.venues = spot.map.venues
	life.clock = func() -> float: return client.server_time.seconds
	life.hours = func() -> float:
		return SaveGame.clock_hours(client.server_time.seconds, client.state.day)
	life.weather = func() -> Dictionary: return client.state.weather
	var interiors := world.get_node_or_null("InteriorGame") as InteriorGame
	life.streamer = interiors.streamer if interiors != null else null
	scene.add_child(life)
	if interiors != null:
		ArenaPlaces.wire(life, interiors.halls)
	var use := NightUse.new()
	use.name = "NachtNutzen"
	use.venues = spot.map.venues
	use.life = life
	use.client = client
	use.modes = spot.modes
	use.others = scene.get_node_or_null("RemotePlayers") as RemotePlayers
	use.counter_far = spot.distance
	if interiors != null:
		use.elsewhere = func() -> bool:
			return interiors.home.is_inside() or interiors.flats.is_inside()
	world.add_child(use)
	var order := NightOrder.new()
	order.name = "NachtKarte"
	order.spot = spot
	order.use = use
	world.add_child(order)
	world.get_node("Hud").add_child(order.card)
	world.get_node("Hud").add_child(order.prompt)
	client.taxi_answered.connect(order.take)
	client.rejected.connect(order.refuse)
	var music := NightMusic.new()
	music.name = "NachtMusik"
	music.life = life
	music.client = client
	scene.add_child(music)
	var show := LightShow.new()
	show.name = "Lichtshow"
	show.life = life
	show.client = client
	show.heard = func(title: String) -> int:
		var radio := world.get_node_or_null("Hud/RadioPlayer") as RadioPlayer
		return radio.heard_ms(title) if radio != null else -1
	scene.add_child(show)
	StageSetup.attach(world, use, show, music)
	world.get_node("Hud").add_child(use.prompt)
	client.taxi_answered.connect(use.take)
	_add_instruments(world, scene, client, use)
	var ask := func(_s: ClientState) -> void:
		client.request(
			func(id: int, me: String) -> Dictionary: return NightMessage.use(id, me, "", -1)
		)
	client.welcomed.connect(ask)
	ask.call(client.state)
	return use


## Organs and pianos: playing the own one, hearing those of the others.
static func _add_instruments(world: Node, scene: Node3D, client: GameClient, use: NightUse) -> void:
	var band := InstrumentBand.new()
	band.name = "Instrumente"
	band.use = use
	scene.add_child(band)
	client.taxi_answered.connect(band.take)
	var play := InstrumentPlay.new()
	play.use = use
	play.band = band
	world.add_child(play)
	world.get_node("Hud").add_child(play.card)
