class_name HomeLink
extends RefCounted
## Connects [InteriorHome] and [HomeEditor] to [GameClient] so every apartment
## loads its server state (or starter Spilunke) and broadcasts live edits to all visitors.


## [param hud]: where the mirror's look editor opens.
static func wire(interiors: InteriorGame, client: GameClient, hud: Node = null) -> void:
	var house := HouseHome.wire(interiors, client, hud)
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
	interiors.editor.closed.connect(func() -> void: interiors.home.furnishing.edited = true)
	var use := _use(interiors, client, hud)
	EscapeChain.hook(interiors.editor, _editor_escape.bind(interiors.editor))
	_visit(interiors, client, hud)
	client.home_received.connect(
		func(owner: String, stand: Dictionary) -> void:
			var furnishing := interiors.home.furnishing
			furnishing.edited = furnishing.edited or interiors.editor.active
			interiors.home.apply_state(owner, stand)
			furnishing.edited = interiors.editor.active
			interiors.editor.update_state(stand, client.state.cash)
			use.apply_state.call_deferred(stand)
	)
	client.state_changed.connect(
		func(s: ClientState) -> void:
			if house.editing():
				interiors.editor.update_state(house.states.get(house.edited, {}), s.cash)
			elif interiors.editor.active and not interiors.flats.is_inside():
				interiors.editor.update_state(interiors.home.furnishing.state(), s.cash)
	)
	client.rejected.connect(
		func(code: String, text: String) -> void:
			if code == HomeDesk.ERR_HOME:
				interiors.editor.show_error(text)
	)
	var flat := _flat(interiors, client, hud)
	interiors.editor.action_requested.connect(
		func(action: Dictionary) -> void:
			var key := flat.typ if flat.editing else interiors.home.model_key
			var where := flat.address if flat.editing else ""
			if house.editing():
				key = house.edited_type()
				where = house.edited
			client.request(
				func(id: int, me: String) -> Dictionary:
					var msg := HomeMessage.change(id, me, action, key)
					if not where.is_empty():
						msg["adresse"] = where
					return msg
			)
	)
	interiors.cash_source = func() -> int: return client.state.cash
	interiors.editor.storage_source = func() -> Array: return client.state.storage
	_wire_flats(interiors.flats, client)


## Own bought apartments: their furnishing and the editor inside them ([FlatHome]).
static func _flat(interiors: InteriorGame, client: GameClient, hud: Node) -> FlatHome:
	var flat := FlatHome.new()
	flat.name = "GekaufteWohnung"
	flat.flats = interiors.flats
	flat.editor = interiors.editor
	flat.hud = hud as CanvasLayer
	flat.avatar_source = func() -> AvatarController: return interiors.avatar()
	flat.cash_source = func() -> int: return client.state.cash
	flat.pets_source = func() -> Array: return client.state.pets.get("liste", [])
	interiors.add_child(flat)
	(hud if hud != null else interiors).add_child(flat.hint)
	interiors.flats.flat_changed.connect(flat.on_flat)
	client.taxi_answered.connect(flat.take)
	client.state_changed.connect(
		func(s: ClientState) -> void:
			if flat.editing:
				interiors.editor.update_state(flat.furnishing.state(), s.cash)
	)
	flat.fetch_wanted.connect(
		func(address: String, typ: String, owner: String) -> void:
			client.request(
				func(id: int, me: String) -> Dictionary:
					var msg := HomeMessage.fetch(id, me, me if owner.is_empty() else owner, typ)
					msg["adresse"] = address
					return msg
			)
	)
	return flat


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
	(hud if hud != null else interiors).add_child(use.more)
	client.welcomed.connect(func(s: ClientState) -> void: use.my_id = s.player_id)
	use.use_requested.connect(
		func(uid: String, part: String) -> void:
			var owner := interiors.home.owner_id
			client.request(
				func(id: int, me: String) -> Dictionary:
					return HomeMessage.use_part(id, me, owner, uid, part)
			)
	)
	return use


## Visits: the bell, the door opener, going to a home one was let into, rating it.
static func _visit(interiors: InteriorGame, client: GameClient, hud: Node) -> void:
	var visit := HomeVisit.new()
	visit.name = "Besuch"
	visit.home = interiors.home
	visit.avatar_source = func() -> AvatarController: return interiors.avatar()
	visit.door_house = interiors.door_house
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
	client.house_received.connect(
		func(house: String, sold: Dictionary, locks: Dictionary) -> void:
			flats.locks.take(house, locks)
			flats.take_house(house, sold)
	)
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
	# Single player has no chat for lines from the server ([method HomeMove.settle_rebuild]).
	client.chat_received.connect(
		func(_id: int, from_name: String, text: String) -> void:
			if from_name.is_empty() and GameContext.net_mode == GameContext.Net.NONE:
				flats.show_message(text)
	)


## Esc / pad B in the editor (or its photo mode) does what the editor's own Esc does.
static func _editor_escape(editor: HomeEditor) -> bool:
	if not editor.active:
		return false
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	editor.input.handle(esc)
	return true
