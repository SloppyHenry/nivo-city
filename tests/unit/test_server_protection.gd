extends "res://tests/test_case.gd"
## Mehrspieler-Schutz: kein Vogel für Gäste, keine Sprünge (auch nicht beim Beitritt oder
## durch viele Meldungen), Testbuchung nur für den Host.

const M := PlayerModeSwitch.Mode
const SPAWN := {"x": 10.0, "z": 20.0, "yaw": 0.0, "modus": 1}

var _core: ServerCore


func before_each() -> void:
	_core = ServerCore.new()
	_core.spawn = SPAWN
	_core.allow_test_booking = true
	_core.local_may_fly = false


func _join(id: String = "anna") -> Dictionary:
	return _core.handle(GameMessage.hello(1, id, "" if id == "lokal" else id))[0]


func _move(x: float, mode: int = M.FUSS, id: String = "anna") -> Array[Dictionary]:
	return _core.handle(GameMessage.movement(2, id, Vector2(x, 20.0), 0.0, mode))


func test_new_player_gets_the_spawn() -> void:
	var lage: Dictionary = _join()["zustand"]["lage"]
	assert_almost_eq(float(lage["x"]), 10.0)
	assert_eq(int(lage["modus"]), M.FUSS)


func test_first_report_cannot_jump() -> void:
	_join()
	var reply := _move(500.0)
	assert_eq(reply[0]["code"], ServerCore.ERR_MOVEMENT)
	assert_almost_eq(float(reply[0]["lage"]["x"]), 10.0)
	assert_false(GameMessage.decode(GameMessage.encode(reply[0])).is_empty())
	assert_eq(_move(12.0), [] as Array[Dictionary])


func test_rejoin_cannot_jump() -> void:
	_join()
	_move(14.0)
	var record := _core.record("anna")
	record.token_hash = ""
	_core.leave("anna")
	_core.tick(600.0)
	_join()
	assert_eq(_move(300.0)[0]["code"], ServerCore.ERR_MOVEMENT)
	assert_eq(_move(14.0), [] as Array[Dictionary])


func test_guest_never_flies_even_in_debug() -> void:
	_core.local_may_fly = true
	_join()
	assert_eq(_move(11.0, M.VOGEL)[0]["code"], ServerCore.ERR_MOVEMENT)
	assert_eq(_core.record("anna").mode, M.FUSS)


func test_host_flies_only_when_allowed() -> void:
	_join("lokal")
	assert_eq(_move(10.0, M.VOGEL, "lokal")[0]["code"], ServerCore.ERR_MOVEMENT)
	_core.local_may_fly = true
	assert_eq(_move(900.0, M.VOGEL, "lokal"), [] as Array[Dictionary])


func test_many_small_reports_add_up_to_the_speed_limit() -> void:
	_join()
	var x := 10.0
	for i: int in 300:
		if _move(x + 1.4).is_empty():
			x += 1.4
		_core.tick(1.0 / 30.0)
	var limit := AvatarController.RUN_SPEED * MovementRules.TOLERANCE * 10.0
	assert_true(x - 10.0 <= limit + MovementCheck.JOIN_BUDGET + 1.5, str(x - 10.0))


func test_switching_modes_gives_no_endless_slack() -> void:
	_join()
	var x := 10.0
	for i: int in 300:
		var mode: int = M.AUTO if i % 2 == 0 else M.FUSS
		if _move(x + 9.0, mode).is_empty():
			x += 9.0
		_core.tick(1.0 / 30.0)
	var limit := CarPhysics.MAX_SPEED * MovementRules.TOLERANCE * 10.0
	var slack := MovementRules.SWITCH_SLACK * 6.0 + MovementCheck.JOIN_BUDGET
	assert_true(x - 10.0 <= limit + slack, str(x - 10.0))


func test_waiting_saves_up_only_a_second() -> void:
	_join()
	_move(10.0)
	_core.tick(60.0)
	assert_eq(_move(60.0)[0]["code"], ServerCore.ERR_MOVEMENT)
	assert_eq(_move(17.0), [] as Array[Dictionary])


func test_booking_only_for_the_host() -> void:
	_join()
	_join("lokal")
	var guest := _core.handle(GameMessage.test_booking(3, "anna"))[0]
	assert_eq(guest["code"], ServerCore.ERR_FORBIDDEN)
	assert_eq(_core.record("anna").wallet.cash, 200)
	assert_eq(_core.handle(GameMessage.test_booking(4, "lokal"))[0]["typ"], "geld_geaendert")


func test_dedicated_server_never_books() -> void:
	var host := GameHost.new()
	host.setup(null)
	assert_false(host._core.allow_test_booking)
	host.free()


func test_no_bird_in_the_mode_switch() -> void:
	var wish := PlayerModeSwitch.Wish
	assert_eq(PlayerModeSwitch.next(M.FUSS, wish.WALK, false, false), M.FUSS)
	assert_eq(PlayerModeSwitch.next(M.AUTO, wish.BIRD, false, false), M.AUTO)
	assert_eq(PlayerModeSwitch.next(M.AUTO, wish.CAR, false, false), M.FUSS)
	assert_eq(PlayerModeSwitch.next(M.AUTO, wish.BIRD, false), M.VOGEL)


func test_client_holds_hides_bird_and_jumps_back() -> void:
	var frame: Array[int] = [1]
	var ends := LocalLink.pair(func() -> int: return frame[0])
	var client := GameClient.new()
	client.setup(ends[0], "anna", "Anna")
	client.may_fly = false
	client.holding = true
	client.report_movement(Vector2.ONE, 0.0, M.FUSS)
	client.holding = false
	client.report_movement(Vector2.ONE, 0.0, M.VOGEL)
	assert_eq(client._movement.take(1.0), {})
	var spots: Array[Dictionary] = []
	client.corrected.connect(func(s: Dictionary) -> void: spots.append(s))
	var error := GameMessage.error(ServerCore.ERR_MOVEMENT, "Sprung")
	error["lage"] = SPAWN
	ends[1].send_request(error)
	frame[0] += 1
	client._process(0.0)
	assert_eq(spots.size(), 1)
	client.free()
