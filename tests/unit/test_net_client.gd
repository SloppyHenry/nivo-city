extends "res://tests/test_case.gd"
## Client in multiplayer: interpolation, other players' figures, disconnection and position.

var _frame: int = 1
var _reasons: Array[String] = []


func before_each() -> void:
	_frame = 1
	_reasons = []


func test_buffer_interpolates_between_samples() -> void:
	var buffer := PoseBuffer.new()
	assert_eq(buffer.sample(1.0), {})
	buffer.add(1.0, Vector2.ZERO, 0.0)
	buffer.add(1.1, Vector2(1.0, 0.0), 0.2)
	var mid := buffer.sample(1.05)
	assert_almost_eq((mid["pos"] as Vector2).x, 0.5, 0.001)
	assert_almost_eq(float(mid["yaw"]), 0.1, 0.001)
	assert_almost_eq((buffer.sample(9.0)["pos"] as Vector2).x, 1.0)
	assert_almost_eq((buffer.sample(0.0)["pos"] as Vector2).x, 0.0)


func test_buffer_does_not_glide_after_a_pause() -> void:
	var buffer := PoseBuffer.new()
	buffer.add(1.0, Vector2.ZERO, 0.0)
	buffer.add(2.0, Vector2(1.0, 0.0), 0.0)
	assert_almost_eq((buffer.sample(1.85)["pos"] as Vector2).x, 0.0, 0.001)
	assert_almost_eq((buffer.sample(1.95)["pos"] as Vector2).x, 0.5, 0.001)


func test_buffer_snaps_over_long_jumps() -> void:
	var buffer := PoseBuffer.new()
	buffer.add(1.0, Vector2.ZERO, 0.0)
	buffer.add(1.1, Vector2(500.0, 0.0), 0.0)
	assert_almost_eq((buffer.sample(1.0)["pos"] as Vector2).x, 500.0)


func test_figures_come_and_go() -> void:
	var view := RemotePlayers.new()
	var anna := {"id": "anna", "name": "Anna", "x": 1.0, "z": 2.0, "yaw": 0.0, "modus": 1}
	view.show_players([anna, {"id": "kaputt"}, 7])
	assert_eq(view.count(), 1)
	var figure := view.figure("anna")
	assert_eq(figure.tag.text, "Anna")
	figure.advance(1.0e12, 0.016)
	assert_almost_eq(figure.position.x, 1.0)
	view.show_players([])
	assert_eq(view.count(), 0)
	view.free()


func test_closed_link_is_reported_once_with_server_text() -> void:
	var ends := LocalLink.pair(func() -> int: return _frame)
	var client := GameClient.new()
	client.setup(ends[0], "anna", "Anna")
	client.disconnected.connect(func(reason: String) -> void: _reasons.append(reason))
	ends[1].send_request(GameMessage.error("voll", "Der Server ist voll"))
	_frame += 1
	client._process(0.0)
	ends[0].closed.emit(NetLink.LOST)
	ends[0].closed.emit(NetLink.LOST)
	assert_eq(_reasons, ["Der Server ist voll"] as Array[String])
	client.free()


func test_other_map_disconnects() -> void:
	var ends := LocalLink.pair(func() -> int: return _frame)
	var client := GameClient.new()
	client.setup(ends[0], "anna", "Anna")
	client.map_checksum = "meine"
	client.disconnected.connect(func(reason: String) -> void: _reasons.append(reason))
	var welcome := GameMessage.welcome(1, "anna", {})
	welcome["karte"] = {"name": "Andere", "pruefsumme": "fremd"}
	ends[1].send_request(welcome)
	_frame += 1
	client._process(0.0)
	assert_false(client.state.welcomed)
	assert_true(_reasons.size() == 1 and _reasons[0].contains("Andere"), str(_reasons))
	client.free()


func test_welcome_carries_spot() -> void:
	var state := ClientState.new()
	state.player_id = "anna"
	var snap := {"lage": {"x": 3.0, "z": 4.0, "yaw": 0.5, "modus": 1}}
	state.apply(GameMessage.welcome(1, "anna", snap))
	assert_eq(state.spot["x"], 3.0)


func test_menu_inputs() -> void:
	assert_eq(MultiplayerScreen.input_problem("Anna", "24560"), "")
	assert_true(MultiplayerScreen.input_problem("A", "24560") != "")
	for port: String in ["", "80", "70000", "abc"]:
		assert_true(MultiplayerScreen.input_problem("Anna", port) != "", port)


func test_map_picker_can_hide_new_map() -> void:
	var with_new := MapPicker.new()
	with_new._fill()
	var without := MapPicker.new()
	without.allow_new = false
	without._fill()
	assert_eq(without.list.get_child_count(), with_new.list.get_child_count() - 1)
	with_new.free()
	without.free()
