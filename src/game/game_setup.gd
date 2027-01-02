class_name GameSetup
extends RefCounted
## Puts the client and (except for a guest) the server into the game world. Single player and
## listen server connect both through a [LocalLink]; a guest only gets its
## network connection from the [NetSession].


## Creates [GameHost], [GameClient] and [RemotePlayers] in [param world].
static func attach(world: Node) -> void:
	var client := GameClient.new()
	client.name = "GameClient"
	var profile := GameContext.pending_profile
	GameContext.pending_profile = {}
	client.avatar_wish = profile.get("avatar", {})
	if GameContext.net_mode != GameContext.Net.JOIN:
		var ends := LocalLink.pair()
		var host := _host(ends[1])
		world.add_child(host)
		var name := str(profile.get("name", GameContext.net_name))
		client.setup(ends[0], GameMessage.LOCAL_PLAYER, name)
	world.add_child(client)
	var modes := world.get_node("PlayerModeSwitch") as PlayerModeSwitch
	# In multiplayer the client only reports once the figure stands at the server's spot.
	var net := GameContext.net_mode
	client.holding = net != GameContext.Net.NONE
	modes.jumped.connect(func() -> void: client.jump_next = true)
	modes.pose_changed.connect(client.report_movement)
	var drive := world.get_node("DriveController") as DriveController
	client.swim = func() -> Dictionary:
		return MovementExtras.of(modes.avatar, _driven(modes, drive))
	client.state_changed.connect(func(s: ClientState) -> void: modes.show_profile(s.avatar))
	client.state_changed.connect(func(s: ClientState) -> void: modes.car_limit = s.car_limit())
	client.state_changed.connect(func(s: ClientState) -> void: modes.car_plan = s.car_plan)
	world.get_node("Hud").add_child(PadHud.new())
	_add_mobil(world, client)
	_add_hud(world.get_node("Hud"), client)
	var hud_view := world.get_node("Hud/HudView") as HudView
	hud_view.own_car = func() -> bool: return drive.driving_own
	hud_view.motion = func() -> Vector2:
		var speed := 0.0 if drive.car == null else drive.car.physics.speed
		return Vector2(speed, modes.car_limit)
	modes.pose_changed.connect(hud_view.show_pose)
	if GameContext.net_mode != GameContext.Net.NONE:
		var chat := ChatPanel.new()
		world.get_node("Hud").add_child(chat)
		client.chat_received.connect(chat.add_line)
		client.chat_removed.connect(chat.remove_line)
		chat.submitted.connect(client.send_chat)
		(world.get_node("Hud/PadHud") as PadHud).set_chat(chat)
	var others := RemotePlayers.new()
	others.name = "RemotePlayers"
	world.get_node("PixelViewport/SubViewport/Scene3D").add_child(others)
	client.players_changed.connect(others.show_players)
	client.profile_received.connect(others.set_profile)
	client.car_received.connect(others.set_car)
	CarStereo.wire(world, client, others)
	client.phone_shown.connect(
		func(id: String, look: Dictionary) -> void:
			if id == client.state.player_id:
				modes.phone = look
			else:
				others.set_phone(id, look)
	)
	var interiors := InteriorGame.new()
	interiors.name = "InteriorGame"
	world.add_child(interiors)
	var scene := world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	interiors.setup(scene, scene.get_node_or_null("Buildings"), modes, world.get_node("Hud"))
	interiors.others = others
	others.metro = MetroWorld.attach(
		scene, interiors, func() -> float: return client.server_time.seconds
	)
	MetroUse.attach(world, client, others.metro)
	ArenaSetup.attach(world, client, interiors)
	var surface := FootSurface.new()
	surface.name = "FootSurface"
	surface.interiors = interiors
	scene.add_child(surface)
	interiors.place_changed.connect(
		func(p: Dictionary) -> void:
			client.place = p
			modes.indoors = not p.is_empty()
	)
	var workshop := WorkshopSpot.new()
	workshop.name = "Werkstatt"
	world.add_child(workshop)
	workshop.setup(interiors.home, modes, world.get_node("Hud"), client)
	BoatSetup.wire(world, client, others)
	PetSetup.attach(world, client, interiors, others)
	HomeLink.wire(interiors, client, world.get_node("Hud"))
	var sweep := SweepGame3D.new()
	sweep.name = "SweepGame3D"
	world.add_child(sweep)
	sweep.setup(scene, modes, world.get_node("Hud"))
	client.state_changed.connect(sweep.show_state)
	sweep.requested.connect(client.request)
	var fries := FriesGame3D.new()
	fries.name = "FriesGame3D"
	world.add_child(fries)
	fries.setup(scene, modes, world.get_node("Hud"))
	client.state_changed.connect(fries.show_state)
	var shops := ShopSetup.attach(world, client)
	if shops != null:
		NightSetup.attach(world, client, shops, StoreSetup.attach(world, client, shops))
	CinemaVisit.attach(world, client)
	ParkingUse.attach(world, client)
	ChargeUse.attach(world, client)
	WorksUse.attach(world, client)  # after the seats, which leave the key to a desk
	RidesUse.attach(world, client)
	StaffTalk.attach(world, client, interiors, modes)
	var talk := ResidentTalk.new()
	talk.name = "Ansprechen"
	world.add_child(talk)
	talk.setup(
		scene.get_node_or_null("CityLife") as CityLife,
		modes,
		world.get_node("Hud") as CanvasLayer,
		client
	)
	(world.get_node("Hud/InventoryPanel") as InventoryPanel).gift_to = talk.key


## The car the player drives; null on foot and as a passenger.
static func _driven(modes: PlayerModeSwitch, drive: DriveController) -> PlayerCar:
	return drive.car if modes.mode == PlayerModeSwitch.Mode.AUTO else null


## Charging stations and the route in the world; a local server gets the same streets.
static func _add_mobil(world: Node, client: GameClient) -> void:
	var scene := world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	var streets := scene.get_node_or_null("Streets") as StreetBuilder
	if streets == null or streets.graph == null:
		return
	var view := MobilView.new()
	view.name = "MobilView"
	scene.add_child(view)
	var city := scene.get_node_or_null("Buildings") as CityBuildings
	var buildings: Array[GlbPlacement] = []
	if city != null:
		buildings = city.placements
	view.build(streets.graph, buildings, streets.plan)
	client.state_changed.connect(view.show_state)
	client.parked_received.connect(view.set_car)
	if view.net != null:
		var life := scene.get_node_or_null("CityLife") as CityLife
		if life != null and life.road != null:
			WaterQuery.use_field(life.road.terrain() as HeightField)
		var solids: RefCounted = null
		if life != null and life.solids != null:
			solids = life.solids.native()
		var minimap := Minimap.new()
		world.get_node("Hud").add_child(minimap)
		minimap.set_city(_city_map(streets, city, view, solids))
		client.state_changed.connect(minimap.show_state)
		var modes := world.get_node("PlayerModeSwitch") as PlayerModeSwitch
		modes.pose_changed.connect(minimap.show_pose)
		var big := NaviMap.new(minimap)
		big.stations = view.stations
		world.get_node("Hud").add_child(big)
		client.state_changed.connect(big.show_state)
		client.rejected.connect(big.show_refusal)
		big.requested.connect(client.request)
		TaxiService.wire(world, view.net, client, minimap)
		_add_map_pads(world, big)
	var host := world.get_node_or_null("GameHost") as GameHost
	if host != null:
		host.share_mobil(view.net, scene.get_node_or_null("CityLife") as CityLife)
		ParkingDesk.share(host.server_core(), buildings)
		WorksDesk.share(host.server_core(), buildings)
		RidesDesk.share(host.server_core(), buildings)
		StaffDesk.share(host.server_core(), buildings)
	OwnCar.wire(world, view.net, client)


## The city as all maps draw it, with charging stations and taxi stands.
static func _city_map(
	streets: StreetBuilder, city: CityBuildings, view: MobilView, solids: RefCounted
) -> CityMapData:
	var houses: Array[GlbPlacement] = []
	var trees: Array[GlbPlacement] = []
	if city != null:
		houses = city.placements
		trees = city.placements + city.kit
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	var data := CityMapData.of(streets.plan, houses, trees, map, streets.graph)
	data.drop_empty_berths(map, solids)
	data.add_spots(&"saeule", view.stations)
	data.add_spots(&"taxi", view.net.taxi_stands())
	return data


## Gamepad buttons of the big map and of the taxi map; the D-pad works the legend.
static func _add_map_pads(world: Node, big: NaviMap) -> void:
	var legend := {
		JOY_BUTTON_RIGHT_SHOULDER: KEY_Z,
		JOY_BUTTON_DPAD_UP: KEY_PAGEUP,
		JOY_BUTTON_DPAD_DOWN: KEY_PAGEDOWN,
		JOY_BUTTON_DPAD_RIGHT: KEY_SPACE,
	}
	var goals := {
		JOY_BUTTON_A: KEY_A,
		JOY_BUTTON_Y: KEY_L,
		JOY_BUTTON_X: KEY_DELETE,
		JOY_BUTTON_LEFT_SHOULDER: KEY_B,
		JOY_BUTTON_LEFT_STICK: KEY_ENTER,
	}
	var pad := world.get_node("Hud/PadHud") as PadHud
	pad.add_window(big, NaviMap.KEY, JOY_BUTTON_DPAD_DOWN, goals.merged(legend))
	var taxi := world.get_node_or_null("Hud/TaxiMap") as TaxiMap
	if taxi != null:
		var ride := {JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_Y: KEY_N}
		pad.add_window(taxi, KEY_ESCAPE, JOY_BUTTON_INVALID, ride.merged(legend))


## HUD view, inventory, order and counter cards, fed from the client's snapshot.
static func _add_hud(hud: Node, client: GameClient) -> void:
	var view := HudView.new()
	hud.add_child(view)
	client.state_changed.connect(view.show_state)
	var inventory := InventoryPanel.new()
	hud.add_child(inventory)
	client.state_changed.connect(inventory.show_state)
	client.rejected.connect(inventory.show_refusal)
	inventory.requested.connect(client.request)
	var orders := OrderPanel.new()
	hud.add_child(orders)
	view.watch_orders(orders)
	client.state_changed.connect(orders.show_state)
	client.rejected.connect(orders.show_refusal)
	orders.requested.connect(client.request)
	var counter := CounterPanel.new()
	hud.add_child(counter)
	client.state_changed.connect(counter.show_state)
	counter.requested.connect(client.request)
	PadWindows.register(hud.get_node("PadHud") as PadHud, inventory, orders, counter)
	RadioPlayer.wire(hud, client)


static func _host(link: GameLink) -> GameHost:
	var host := GameHost.new()
	host.name = "GameHost"
	host.setup(link)
	if link != null:
		host.call_deferred(&"_open_phone")
	return host
