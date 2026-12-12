class_name HomeLink
extends RefCounted
## Connects [InteriorHome] and [HomeEditor] to [GameClient] so every apartment
## loads its server state (or starter Spilunke) and broadcasts live edits to all visitors.


static func wire(interiors: InteriorGame, client: GameClient) -> void:
	interiors.home.entered.connect(
		func(owner: String, model_key: String) -> void:
			client.request_home(owner, model_key)
	)
	interiors.home.left.connect(interiors.editor.close)
	client.home_received.connect(
		func(owner: String, stand: Dictionary) -> void:
			interiors.home.apply_state(owner, stand)
			interiors.editor.update_state(stand, client.state.cash)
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
			client.request_home_action(action, interiors.home.model_key)
	)
	interiors.cash_source = func() -> int: return client.state.cash
