extends "res://tests/test_case.gd"
## Figure on the server: check at `hallo` and on change, distribution to everyone,
## saving; plus the way through the client.

var _core: ServerCore


func before_each() -> void:
	_core = ServerCore.new()


static func _avatar(seed_value: int) -> Dictionary:
	return AvatarProfile.generate(seed_value).to_dict()


## `hallo` as it arrives over the wire (JSON knows only one number type).
func _join(id: String, name: String, avatar: Dictionary = {}) -> Array[Dictionary]:
	var msg := GameMessage.hello(1, id, name, "", avatar)
	return _core.handle(GameMessage.decode(GameMessage.encode(msg)))


## The next `profil` messages as "recipient<id".
func _profiles() -> Dictionary:
	var out := {}
	for msg: Dictionary in _core.tick(0.01):
		if msg["typ"] == GameMessage.PROFIL:
			out["%s<%s" % [msg["spieler_id"], msg["id"]]] = msg["avatar"]
	return out


func test_hello_takes_over_name_and_avatar() -> void:
	var replies := _join(GameMessage.LOCAL_PLAYER, "Mira", _avatar(3))
	assert_eq(replies.size(), 1)
	var profile: Dictionary = replies[0]["zustand"]["profil"]
	assert_eq(profile["name"], "Mira")
	assert_eq(profile["avatar"], _avatar(3))


func test_local_player_with_bad_name_stays_guest() -> void:
	_join(GameMessage.LOCAL_PLAYER, "x!")
	assert_eq(_core.record(GameMessage.LOCAL_PLAYER).name, ServerSections.DEFAULT_NAME)


func test_bad_avatar_is_refused_but_the_join_counts() -> void:
	var bad := _avatar(3)
	bad["teile"]["kopf"] = "toaster"
	var replies := _join("anna", "Anna", bad)
	assert_eq(replies.size(), 2)
	assert_eq(replies[0]["typ"], GameMessage.WILLKOMMEN)
	assert_eq(replies[1]["code"], ServerCore.ERR_AVATAR)
	assert_eq(_core.record("anna").avatar, AvatarProfile.fallback("anna"))


func test_everyone_learns_every_avatar() -> void:
	_join("anna", "Anna", _avatar(1))
	assert_true(_profiles().is_empty(), "allein: keine Post")
	_join("ben", "Ben", _avatar(2))
	var sent := _profiles()
	assert_eq(sent.size(), 2)
	assert_eq(sent.get("anna<ben"), _avatar(2))
	assert_eq(sent.get("ben<anna"), _avatar(1))
	assert_true(_profiles().is_empty(), "nur einmal")


func test_change_is_checked_stored_and_shared() -> void:
	_join("anna", "Anna", _avatar(1))
	_join("ben", "Ben", _avatar(2))
	_profiles()
	var replies := _core.handle(GameMessage.avatar_change(5, "anna", _avatar(9)))
	assert_eq(replies[0]["typ"], GameMessage.ZUSTAND)
	assert_eq(replies[0]["zustand"]["profil"]["avatar"], _avatar(9))
	assert_eq(replies[0]["zustand"]["profil"]["name"], "Anna", "Name bleibt")
	var sent := _profiles()
	assert_eq(sent.keys(), ["ben<anna"])
	var bad := _avatar(4)
	bad["farben"]["haut"] = 50
	replies = _core.handle(GameMessage.avatar_change(6, "anna", bad))
	assert_eq(replies[0]["code"], ServerCore.ERR_AVATAR)
	assert_eq(_core.record("anna").avatar, _avatar(9))
	assert_true(_profiles().is_empty())


func test_change_needs_a_hello() -> void:
	var replies := _core.handle(GameMessage.avatar_change(1, "anna", _avatar(1)))
	assert_eq(replies[0]["code"], ServerCore.ERR_UNKNOWN_PLAYER)


func test_mail_to_a_leaver_is_dropped() -> void:
	_join("anna", "Anna")
	_join("ben", "Ben")
	_core.leave("anna")
	assert_eq(_profiles().keys(), ["ben<anna"])


func test_avatar_survives_world_store_and_savegame_sections() -> void:
	_join("anna", "Anna", _avatar(8))
	var stored: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(_core)))
	var next := ServerCore.new()
	WorldStore.apply(next, stored)
	assert_eq(next.record("anna").avatar, _avatar(8))
	var sections: Dictionary = JSON.parse_string(JSON.stringify(_core.state_of("anna")))
	assert_eq(ServerSections.sanitize(sections)["profil"]["avatar"], _avatar(8))
	sections["profil"]["avatar"] = {"teile": "kaputt"}
	var clean: Dictionary = ServerSections.sanitize(sections)["profil"]["avatar"]
	assert_eq(clean, {"seed": ServerSections.DEFAULT_AVATAR_SEED})


## Client and server via [LocalLink]: wish on joining, change only with the reply.
func test_client_changes_avatar_over_the_link() -> void:
	var frame: Array[int] = [0]
	var ends := LocalLink.pair(func() -> int: return frame[0])
	var hub := ServerHub.new(_core)
	hub.add_local(ends[1])
	var client := GameClient.new()
	client.setup(ends[0], GameMessage.LOCAL_PLAYER, "Mira")
	client.avatar_wish = _avatar(1)
	var step := func() -> void:
		frame[0] += 1
		hub.tick(0.01)
		frame[0] += 1
		client._process(0.01)
	client.join()
	step.call()
	assert_eq(client.state.avatar, _avatar(1))
	client.request_avatar(_avatar(2))
	assert_eq(client.state.avatar, _avatar(1), "noch keine Antwort")
	step.call()
	assert_eq(client.state.avatar, _avatar(2))
	client.free()


## Suggestion in the editor: the last confirmed figure, otherwise the default figure.
func test_editor_suggests_the_stored_avatar() -> void:
	AvatarStore.path = "user://test_flow_avatar.json"
	assert_eq(NewGameFlow.suggestion().to_dict(), AvatarConfig.new().to_dict())
	AvatarStore.save("Mira", _avatar(6))
	assert_eq(NewGameFlow.suggestion().to_dict(), _avatar(6))
	DirAccess.remove_absolute(AvatarStore.path)
	AvatarStore.path = AvatarStore.PATH


## Other players wear the received profile, even if it arrives before the figure.
func test_remote_figures_wear_received_profiles() -> void:
	var others := RemotePlayers.new()
	var first := AvatarProfile.generate(3).to_dict()
	others.set_profile("ben", "Ben", first)
	others.show_players([{"id": "ben", "name": "Ben", "x": 0.0, "z": 0.0, "yaw": 0.0, "modus": 1}])
	var figure := others.figure("ben")
	assert_eq(figure.body.config.to_dict(), first, "beim Anlegen")
	var second := AvatarProfile.generate(8).to_dict()
	others.set_profile("ben", "Ben", second)
	assert_eq(figure.body.config.to_dict(), second, "umgezogen")
	others.set_profile("ben", "Ben", {"quatsch": 1})
	assert_eq(figure.body.config.to_dict(), second, "Ungültiges ignoriert")
	others.free()


## A state arrives every game minute (one second): checking the figure must not read the disk.
func test_states_do_not_list_the_model_folder_again() -> void:
	var look := AvatarProfile.generate(5)
	look.accessories.assign(AvatarCheck.catalog().options("accessoires").slice(0, 3))
	assert_eq(look.accessories.size(), 3, "Figur mit Zubehör")
	var before := AvatarCatalog.listings
	assert_eq(before, 1, "einmal gelesen")
	for i: int in 20:
		var profile := ServerSections.profile({"avatar": look.to_dict()})
		assert_eq(profile["avatar"], look.to_dict())
	assert_eq(AvatarCatalog.listings, before)
