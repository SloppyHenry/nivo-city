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
	modes.bird_allowed = (
		net == GameContext.Net.NONE or net == GameContext.Net.HOST and OS.is_debug_build()
	)
	client.may_fly = modes.bird_allowed
	client.holding = net != GameContext.Net.NONE
	modes.pose_changed.connect(client.report_movement)
	client.state_changed.connect(func(s: ClientState) -> void: modes.show_profile(s.avatar))
	_add_hud(world.get_node("Hud"), client)
	if GameContext.net_mode != GameContext.Net.NONE:
		var chat := ChatPanel.new()
		world.get_node("Hud").add_child(chat)
		client.chat_received.connect(chat.add_line)
		client.chat_removed.connect(chat.remove_line)
		chat.submitted.connect(client.send_chat)
	var others := RemotePlayers.new()
	others.name = "RemotePlayers"
	world.get_node("PixelViewport/SubViewport/Scene3D").add_child(others)
	client.players_changed.connect(others.show_players)
	client.profile_received.connect(others.set_profile)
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
	interiors.place_changed.connect(func(p: Dictionary) -> void: client.place = p)


## Status line, inventory, order and counter cards, fed from the client's snapshot.
static func _add_hud(hud: Node, client: GameClient) -> void:
	var status := StatusLine.new()
	hud.add_child(status)
	client.state_changed.connect(status.show_state)
	var inventory := InventoryPanel.new()
	hud.add_child(inventory)
	client.state_changed.connect(inventory.show_state)
	var orders := OrderPanel.new()
	hud.add_child(orders)
	client.state_changed.connect(orders.show_state)
	client.rejected.connect(orders.show_refusal)
	orders.requested.connect(client.request)
	var counter := CounterPanel.new()
	hud.add_child(counter)
	client.state_changed.connect(counter.show_state)
	counter.requested.connect(client.request)


static func _host(link: GameLink) -> GameHost:
	var host := GameHost.new()
	host.name = "GameHost"
	host.setup(link)
	if GameContext.net_mode == GameContext.Net.HOST:
		var map := MapSource.map_for(MapSource.LEGACY_PLAN)
		var ref := SaveGame.map_ref(MapSource.active_dir, "" if map == null else map.map_name)
		var id := str(ref["id"])
		var spawn := {} if map == null else ServerSpawn.of(map)
		host.load_world(ServerArgs.NEONTAL if id.is_empty() else id, ref, spawn)
		var active := MapSource.active_dir
		host.share_map(MapSource.NEONTAL_DIR if active.is_empty() else active)
	return host
