extends "res://tests/test_case.gd"
## Server core: starting money, wallet, clock, greeting, movement check, test booking.

const M := PlayerModeSwitch.Mode
const ID := "lokal"


func _greeted() -> ServerCore:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, ID))
	return core


func _move(core: ServerCore, pos: Vector2, mode: int, wait: float = 0.1) -> Array[Dictionary]:
	core.tick(wait)
	return core.handle(GameMessage.movement(2, ID, pos, 0.0, mode)).filter(
		func(m: Dictionary) -> bool: return m["typ"] == GameMessage.FEHLER
	)


func test_hello_gives_welcome_with_full_state() -> void:
	var core := ServerCore.new()
	var out := core.handle(GameMessage.hello(9, ID))
	assert_eq(out.size(), 1)
	assert_eq(str(out[0]["typ"]), GameMessage.WILLKOMMEN)
	assert_eq(int(out[0]["anfrage_id"]), 9)
	assert_eq(str(out[0]["spieler_id"]), ID)
	var state: Dictionary = out[0]["zustand"]
	assert_eq(str(state["profil"]["name"]), "Gast")
	assert_eq(int(state["profil"]["avatar"]["seed"]), ServerSections.DEFAULT_AVATAR_SEED)
	assert_eq(int(state["geld"]["bar"]), 200)
	assert_eq(int(state["geld"]["konto"]), 0)
	assert_almost_eq(float(state["uhr"]["sekunden"]), 0.0)
	assert_eq(GameMessage.problem(out[0]), "")


func test_second_hello_keeps_money() -> void:
	var core := _greeted()
	core.record(ID).wallet.book(-50, "test", 0.0)
	var out := core.handle(GameMessage.hello(2, ID))
	assert_eq(int(out[0]["zustand"]["geld"]["bar"]), 150)


func test_wallet_start_never_negative() -> void:
	var wallet := Wallet.opening(0.0)
	assert_eq(wallet.cash, 200)
	assert_eq(str(wallet.entries[0]["grund"]), "start")
	assert_false(wallet.book(-201, "test", 1.0), "zu viel")
	assert_eq(wallet.cash, 200)
	assert_false(wallet.book(0, "test", 1.0), "nichts")
	assert_false(wallet.book(5, "", 1.0), "ohne Grund")
	assert_false(wallet.book(Wallet.MAX_AMOUNT, "test", 1.0), "zu groß")
	assert_true(wallet.book(-200, "test", 1.0), "alles")
	assert_eq(wallet.cash, 0)
	wallet.restore({"bar": -5, "konto": -1})
	assert_eq(wallet.cash, 0)
	assert_eq(wallet.bank, 0)


func test_wallet_log_is_limited() -> void:
	var wallet := Wallet.opening(0.0)
	for i: int in 80:
		wallet.book(1, "test", float(i))
	assert_eq(wallet.entries.size(), Wallet.MAX_ENTRIES)
	assert_eq(int(wallet.entries[-1]["bar"]), 280)
	assert_almost_eq(float(wallet.entries[0]["zeit"]), 30.0)


func test_clock_counts_only_without_pause() -> void:
	var clock := GameClock.new()
	clock.advance(30.0)
	clock.paused = true
	clock.advance(100.0)
	assert_almost_eq(clock.seconds, 30.0)
	clock.paused = false
	clock.advance(-5.0)
	assert_almost_eq(clock.seconds, 30.0)
	assert_almost_eq(clock.hours(), 21.5)


func test_tick_pushes_state_once_per_game_minute() -> void:
	var core := _greeted()
	assert_eq(core.tick(0.6).size(), 0)
	var out := core.tick(0.6)
	assert_eq(out.size(), 1)
	assert_eq(str(out[0]["typ"]), GameMessage.ZUSTAND)
	core.clock.paused = true
	assert_eq(core.tick(5.0).size(), 0, "Pause")


func test_requests_need_hello() -> void:
	var core := ServerCore.new()
	var out := core.handle(GameMessage.movement(1, ID, Vector2.ZERO, 0.0, M.FUSS))
	assert_eq(str(out[0]["code"]), ServerCore.ERR_UNKNOWN_PLAYER)
	assert_eq(int(out[0]["anfrage_id"]), 1)


func test_broken_and_foreign_messages_give_error() -> void:
	var core := _greeted()
	var bad: Array[Dictionary] = [
		{},
		{"typ": "gibtsnicht"},
		GameMessage.hello(1, ""),
		GameMessage.hello(1, "x".repeat(40)),
		GameMessage.state(ID, {}),
		GameMessage.error("a", "b"),
		GameMessage.movement(1, ID, Vector2.ZERO, 0.0, 9),
	]
	for msg: Dictionary in bad:
		var out := core.handle(msg)
		assert_eq(out.size(), 1, str(msg))
		assert_eq(str(out[0]["typ"]), GameMessage.FEHLER, str(msg))


func test_walking_and_driving_are_accepted() -> void:
	var core := _greeted()
	assert_eq(_move(core, Vector2.ZERO, M.FUSS).size(), 0, "erste Lage")
	var pos := Vector2.ZERO
	for i: int in 20:
		pos.x += AvatarController.RUN_SPEED * 0.1
		assert_eq(_move(core, pos, M.FUSS).size(), 0, "rennen %d" % i)
	pos += Vector2(6.0, 0.0)
	assert_eq(_move(core, pos, M.AUTO).size(), 0, "einsteigen")
	for i: int in 20:
		pos.x += CarPhysics.MAX_SPEED * 0.1
		assert_eq(_move(core, pos, M.AUTO).size(), 0, "fahren %d" % i)
	assert_eq(_move(core, pos + Vector2(0.0, 2.5), M.FUSS).size(), 0, "aussteigen")


func test_jumps_are_rejected() -> void:
	var core := _greeted()
	_move(core, Vector2.ZERO, M.FUSS)
	var out := _move(core, Vector2(5.0, 0.0), M.FUSS)
	assert_eq(out.size(), 1, "zu Fuß 50 m/s")
	assert_eq(str(out[0]["code"]), ServerCore.ERR_MOVEMENT)
	assert_eq(core.record(ID).position, Vector2.ZERO, "verworfen")
	_move(core, Vector2.ZERO, M.AUTO)
	assert_eq(_move(core, Vector2(30.0, 0.0), M.AUTO).size(), 1, "Auto 300 m/s")
	assert_eq(_move(core, Vector2(2.0e6, 0.0), M.FUSS).size(), 1, "außerhalb")


func test_waiting_saves_up_a_second_and_local_jumps_are_free() -> void:
	var core := _greeted()
	_move(core, Vector2.ZERO, M.AUTO)
	assert_eq(_move(core, Vector2(200.0, 0.0), M.AUTO, 10.0).size(), 1, "nichts angespart")
	assert_eq(_move(core, Vector2(30.0, 0.0), M.AUTO).size(), 0, "eine Sekunde Fahrt")
	assert_eq(_move(core, Vector2(900.0, 900.0), M.FUSS).size(), 1, "ohne Ansage")
	var msg := GameMessage.movement(9, ID, Vector2(900.0, 900.0), 0.0, M.FUSS)
	msg["sprung"] = 1
	var errors := core.handle(msg).filter(
		func(m: Dictionary) -> bool: return m["typ"] == GameMessage.FEHLER
	)
	assert_eq(errors.size(), 0, "Sprung %s" % str(errors))


func test_restore_accepts_next_position_and_pushes_state() -> void:
	var core := _greeted()
	_move(core, Vector2.ZERO, M.FUSS)
	var data := {"profil": {"name": "Ada"}, "geld": {"bar": 77}, "uhr": {"sekunden": 90.0}}
	var out := core.restore(ID, data)
	assert_eq(out.size(), 1)
	assert_eq(int(out[0]["zustand"]["geld"]["bar"]), 77)
	assert_eq(str(core.state_of(ID)["profil"]["name"]), "Ada")
	assert_almost_eq(core.clock.seconds, 90.0)
	assert_eq(_move(core, Vector2(500.0, 0.0), M.FUSS).size(), 0, "geladene Stelle")


func test_restore_before_hello_keeps_saved_money() -> void:
	var core := ServerCore.new()
	assert_eq(core.restore(ID, {"geld": {"bar": 5, "konto": 3}}).size(), 0)
	var out := core.handle(GameMessage.hello(1, ID))
	assert_eq(int(out[0]["zustand"]["geld"]["bar"]), 5)
	assert_eq(int(out[0]["zustand"]["geld"]["konto"]), 3)


func test_test_booking_only_when_allowed() -> void:
	var core := _greeted()
	var no := core.handle(GameMessage.test_booking(3, ID))
	assert_eq(str(no[0]["code"]), ServerCore.ERR_FORBIDDEN)
	assert_eq(core.record(ID).wallet.cash, 200)
	core.allow_test_booking = true
	var yes := core.handle(GameMessage.test_booking(4, ID))
	assert_eq(str(yes[0]["typ"]), GameMessage.GELD_GEAENDERT)
	assert_eq(int(yes[0]["bar"]), 210)
	assert_eq(int(yes[0]["betrag"]), 10)
	assert_eq(int(yes[0]["anfrage_id"]), 4)
	assert_eq(GameMessage.problem(yes[0]), "")


func test_server_sections_repair_garbage() -> void:
	var garbage: Array[Variant] = [
		null,
		5,
		{},
		{"profil": 1, "geld": [], "uhr": "x"},
		{"profil": {"name": 7, "avatar": []}, "geld": {"bar": "viel"}, "uhr": {"sekunden": NAN}},
	]
	for raw: Variant in garbage:
		assert_eq(ServerSections.sanitize(raw), ServerSections.defaults(), str(raw))
	var long := ServerSections.sanitize({"profil": {"name": "  " + "a".repeat(40) + "  "}})
	assert_eq(str(long["profil"]["name"]).length(), ServerSections.NAME_LENGTH)
	var huge := {"profil": {"avatar": {"a": "x".repeat(5000)}}}
	assert_eq(ServerSections.sanitize(huge), ServerSections.defaults())


func test_remove_player_drops_record_for_good() -> void:
	var core := _greeted()
	core.ensure("k7").wallet.book(-20, "test", 0.0)
	core.dirty = false
	assert_true(PlayerRemoval.run(core, "k7"))
	assert_true(core.dirty)
	assert_true(core.record("k7") == null)
	assert_false(PlayerRemoval.run(core, "k7"))
	assert_eq(int(core.ensure("k7").wallet.to_dict()["bar"]), 200)
