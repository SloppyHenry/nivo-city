class_name BoatSetup
extends RefCounted
## Puts the boats into the world: fleet, helm control, key hint and the berths of a local server.


## Called by [GameSetup] once traffic, taxis and the other players exist.
static func wire(world: Node, client: GameClient, others: RemotePlayers) -> void:
	var scene := world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	var life := scene.get_node_or_null("CityLife") as CityLife
	if life == null or not ClassDB.class_exists(BoatPhysics.NATIVE):
		return
	WaterQuery.use_field(life.road.terrain() as HeightField)
	var modes := world.get_node("PlayerModeSwitch") as PlayerModeSwitch
	var fleet := BoatFleet.new()
	fleet.name = "BoatFleet"
	scene.add_child(fleet)
	fleet.setup(null if life.solids == null else life.solids.native(), others)
	var helm := BoatController.new()
	helm.name = "BoatController"
	world.add_child(helm)
	helm.setup(client, modes, life, fleet)
	helm.taxi_near = func(at: Vector2) -> float:
		var taxi := world.get_node_or_null("TaxiService") as TaxiService
		return INF if taxi == null else taxi.distance(at)
	_connect(world, helm)
	_bump(world, modes, fleet)
	_share(world, client, life, fleet)


static func _connect(world: Node, helm: BoatController) -> void:
	helm.client.taxi_answered.connect(
		func(msg: Dictionary) -> void:
			if str(msg["typ"]) == BoatMessage.LIST:
				helm.on_list(msg["liste"])
	)
	helm.client.rejected.connect(helm.refused)
	helm.client.state_changed.connect(_fetch_once.bind(helm.client, helm.fleet))
	helm.say = func(text: String) -> void:
		var game := world.get_node_or_null("GameSession") as GameSession
		if game != null:
			game.show_notice(text)
	var prompt := ActionPrompt.new()
	prompt.name = "BoatPrompt"
	prompt.verb = "Boot steuern"
	prompt.source = helm.can_board
	world.get_node("Hud").add_child(prompt)


## Asks for the boats once the server says there are some.
static func _fetch_once(state: ClientState, client: GameClient, fleet: BoatFleet) -> void:
	if state.boats and not fleet.has_meta(&"asked"):
		fleet.set_meta(&"asked", true)
		client.request(BoatMessage.fetch)


## Figures on foot and swimmers do not go through a hull; cars are never near one.
static func _bump(world: Node, modes: PlayerModeSwitch, fleet: BoatFleet) -> void:
	var drive := world.get_node("DriveController") as DriveController
	var more := drive.more_boxes
	drive.more_boxes = func(at: Vector2) -> Array[Vector3]:
		var out: Array[Vector3] = []
		if more.is_valid():
			out.append_array(more.call(at))
		if modes.avatar != null:
			out.append_array(fleet.boxes(at, modes.avatar.position.y))
		return out


## A local server gets the berths now and again whenever the map editor starts the game.
static func _share(world: Node, client: GameClient, life: CityLife, fleet: BoatFleet) -> void:
	var host := world.get_node_or_null("GameHost") as GameHost
	if host == null:
		return
	BoatDesk.share(host.server_core(), MapSource.map_for(MapSource.LEGACY_PLAN), life)
	var build := world.get_node_or_null("BuildMode") as BuildMode
	if build == null:
		return
	build.mode_changed.connect(
		func(mode: BuildSwitch.Mode) -> void:
			fleet.visible = mode == BuildSwitch.Mode.SPIELEN
			if fleet.visible:
				BoatDesk.share(host.server_core(), build.map, life)
				client.request(BoatMessage.fetch)
	)
