class_name HomeLink
extends RefCounted
## Connects [InteriorHome] and [HomeEditor] to [GameClient] so every apartment
## loads its server state (or starter Spilunke) and broadcasts live edits to all visitors.


## [param hud]: where the mirror's look editor opens.
static func wire(interiors: InteriorGame, client: GameClient, hud: Node = null) -> void:
	interiors.look_wanted.connect(
		func() -> void:
			interiors.look_open = true
			var look := MirrorLook.open(hud if hud != null else interiors, client)
			look.closed.connect(func() -> void: interiors.look_open = false)
	)
	interiors.home.entered.connect(
		func(owner: String, model_key: String) -> void: client.request_home(owner, model_key)
	)
	interiors.home.left.connect(interiors.editor.close)
	var use := _use(interiors, client, hud)
	_visit(interiors, client, hud)
	client.home_received.connect(
		func(owner: String, stand: Dictionary) -> void:
			interiors.home.apply_state(owner, stand)
			interiors.editor.update_state(stand, client.state.cash)
			use.apply_state.call_deferred(stand)
	)
	client.state_changed.connect(
		func(s: ClientState) -> void:
			if interiors.editor.active:
				interiors.editor.update_state(interiors.home.furnishing.state(), s.cash)
	)
	client.rejected.connect(
		func(code: String, text: String) -> void:
			if code == HomeDesk.ERR_HOME:
				interiors.editor.show_error(text)
	)
	interiors.editor.action_requested.connect(
		func(action: Dictionary) -> void:
			var key := interiors.home.model_key
			client.request(
				func(id: int, me: String) -> Dictionary:
					return HomeMessage.change(id, me, action, key)
			)
	)
	interiors.cash_source = func() -> int: return client.state.cash
	interiors.editor.storage_source = func() -> Array: return client.state.storage
	_wire_flats(interiors.flats, client)


## Using furniture inside a home ([HomeUse]): requests to the server, answers as a toast.
static func _use(interiors: InteriorGame, client: GameClient, hud: Node) -> HomeUse:
	var use := HomeUse.new()
	use.name = "MoebelNutzen"
	use.home = interiors.home
	use.editor = interiors.editor
	use.others = interiors.others
	use.my_id = client.state.player_id
	use.avatar_source = func() -> AvatarController: return interiors.avatar()
	interiors.add_child(use)
	(hud if hud != null else interiors).add_child(use.hint)
	client.welcomed.connect(func(s: ClientState) -> void: use.my_id = s.player_id)
	use.use_requested.connect(
		func(uid: String) -> void:
			var owner := interiors.home.owner_id
			client.request(
				func(id: int, me: String) -> Dictionary:
					return HomeMessage.use_piece(id, me, owner, uid)
			)
	)
	return use


## Visits: the bell, the door opener, going to a home one was let into, rating it.
static func _visit(interiors: InteriorGame, client: GameClient, hud: Node) -> void:
	var visit := HomeVisit.new()
	visit.name = "Besuch"
	visit.home = interiors.home
	visit.avatar_source = func() -> AvatarController: return interiors.avatar()
	interiors.add_child(visit)
	(hud if hud != null else interiors).add_child(visit.notice)
	client.taxi_answered.connect(visit.take)
	visit.request_wanted.connect(
		func(action: String, fields: Dictionary) -> void:
			client.request(
				func(id: int, me: String) -> Dictionary:
					return HomeMessage.visit(id, me, action, fields)
			)
	)


## Apartments of all buildings: house states, actions, and their errors.
static func _wire_flats(flats: InteriorFlats, client: GameClient) -> void:
	flats.my_id = client.state.player_id
	client.welcomed.connect(func(s: ClientState) -> void: flats.my_id = s.player_id)
	client.house_received.connect(flats.take_house)
	var ask_house := func(house: String) -> void:
		client.request(
			func(id: int, me: String) -> Dictionary: return HomeMessage.house(id, me, house)
		)
	flats.house_wanted.connect(ask_house)
	flats.action_requested.connect(
		func(action: String, address: String) -> void:
			client.request(
				func(id: int, me: String) -> Dictionary:
					return HomeMessage.flat_action(id, me, action, address)
			)
			ask_house.call(address.get_slice("#", 0))
	)
	client.rejected.connect(
		func(code: String, text: String) -> void:
			if code == FlatDesk.ERR_FLAT:
				flats.show_message(text)
	)
