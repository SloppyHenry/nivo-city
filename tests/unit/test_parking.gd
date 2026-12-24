extends "res://tests/test_case.gd"
## Parking sites on the server ([ParkingDesk]): ticket at the entrance, bays, paying, the way out
## that always opens, towing, blocked lanes, the save. The rules themselves are tested in Rust.

const M := PlayerModeSwitch.Mode
const ID := "lokal"
const TestMobil := preload("res://tests/unit/test_mobil.gd")
## The city car park at the origin: entrance at (6.1, -6.4) towards +z, exit at (-15.9, -9.0).
const LOT := "parken/park_lot_city"
const IN_X := 6.1
const OUT_X := -15.9


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.mobil = MobilNet.of(TestMobil._graph())
	core.handle(GameMessage.hello(1, ID))
	_go(core, Vector2(IN_X, -30), M.FUSS)
	_put_car(core, Vector2(IN_X, -28))
	ParkingSites.of(core).place_raw([ParkingSites.entry(LOT, Transform3D.IDENTITY)])
	return core


func _ready_to_run() -> bool:
	return ClassDB.class_exists(ParkingSites.NATIVE) and OwnCarRules.available()


static func _put_car(core: ServerCore, at: Vector2) -> void:
	for f: Dictionary in core.record(ID).leben["fahrzeuge"]:
		f.merge({"x": at.x, "z": at.y, "yaw": 0.0, "abgestellt": true}, true)


## Walks or drives in steps the movement check accepts; what the server says on the way.
func _go(core: ServerCore, to: Vector2, mode: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var player := core.record(ID)
	var from := player.position if player.has_position else to
	var step := 5.0 if mode == M.AUTO else 3.0
	var steps := maxi(1, ceili(from.distance_to(to) / step))
	for i: int in range(1, steps + 1):
		core.clock.advance(0.5)
		core.tick(0.5)
		var at := from.lerp(to, float(i) / steps)
		out.append_array(core.handle(GameMessage.movement(2, ID, at, 0.0, mode)))
		out.append_array(ParkingDesk.tick(core, 0.5))
	return out


func _site(core: ServerCore) -> String:
	return str(ParkingSites.of(core).view()[0]["id"])


func _free(core: ServerCore) -> int:
	return int(ParkingSites.of(core).view()[0]["frei"])


func _button(core: ServerCore, type: String) -> Array[Dictionary]:
	return core.handle(ParkingMessage.button(type, 9, ID, _site(core)))


static func _errors(out: Array[Dictionary]) -> Array[Dictionary]:
	return out.filter(func(m: Dictionary) -> bool: return m["typ"] == GameMessage.FEHLER)


## Gets in, takes a ticket and drives onto the site.
func _drive_in(core: ServerCore) -> void:
	core.handle(MobilMessage.board(3, ID, true))
	_go(core, Vector2(IN_X, -11), M.AUTO)
	var out := _button(core, ParkingMessage.PARKEN_EINFAHRT)
	assert_eq(_errors(out).size(), 0, "ticket at the entrance")
	_go(core, Vector2(IN_X, 0), M.AUTO)


## Leaves the car at [param at] and steps out.
func _leave_car(core: ServerCore, at: Vector2) -> void:
	_go(core, at, M.AUTO)
	core.handle(MobilMessage.leave_car(5, ID, at, 0.0))
	_go(core, at + Vector2(2, 0), M.FUSS)


func test_messages_survive_the_wire() -> void:
	var msgs: Array[Dictionary] = [
		ParkingMessage.enter(1, ID, "a@1,2", Vector3(4.5, 2.0, 1.5)),
		ParkingMessage.button(ParkingMessage.PARKEN_ZAHLEN, 2, ID, "a@1,2"),
		ParkingMessage.ask(3, ID),
		ParkingMessage.state(ID, [], {"offen": 0}),
	]
	for msg: Dictionary in msgs:
		assert_eq(GameMessage.problem(msg), "", str(msg["typ"]))
		assert_false(GameMessage.decode(GameMessage.encode(msg)).is_empty(), str(msg["typ"]))


func test_a_stay_from_ticket_to_street() -> void:
	if not _ready_to_run():
		return
	var core := _core()
	assert_eq(_free(core), 13)
	_drive_in(core)
	assert_eq(_free(core), 12, "a bay is promised")
	var bay := _bay(core, 4)
	_leave_car(core, bay)
	assert_true(ParkingSites.of(core).native.call(&"has_bay", "own:" + ID), "stands in a bay")
	assert_eq(_free(core), 12)
	core.clock.advance(300.0)
	var cash := core.record(ID).wallet.cash
	var paid := _button(core, ParkingMessage.PARKEN_ZAHLEN)
	assert_eq(_errors(paid).size(), 0, "paid on foot")
	assert_true(core.record(ID).wallet.cash < cash, "it costs money after two hours")
	var money := paid.filter(
		func(m: Dictionary) -> bool: return m["typ"] == GameMessage.GELD_GEAENDERT
	)
	assert_eq(str(money[0]["grund"]), ParkingDesk.REASON)
	core.handle(MobilMessage.board(6, ID, true))
	_go(core, Vector2(OUT_X, -5), M.AUTO)
	cash = core.record(ID).wallet.cash
	assert_eq(_errors(_button(core, ParkingMessage.PARKEN_AUSFAHRT)).size(), 0)
	_go(core, Vector2(OUT_X, -20), M.AUTO)
	assert_eq(core.record(ID).wallet.cash, cash, "already paid")
	assert_eq(_free(core), 13, "the bay is free again")


func test_without_money_the_way_out_opens_and_the_rest_stays_open() -> void:
	if not _ready_to_run():
		return
	var core := _core()
	_drive_in(core)
	core.clock.advance(600.0)
	core.record(ID).wallet.restore({"bar": 1, "konto": 2})
	_go(core, Vector2(OUT_X, -5), M.AUTO)
	assert_eq(_errors(_button(core, ParkingMessage.PARKEN_AUSFAHRT)).size(), 0)
	assert_eq(core.record(ID).wallet.to_dict(), {"bar": 0, "konto": 0}, "cash, then the account")
	_go(core, Vector2(OUT_X, -20), M.AUTO)
	assert_eq(_free(core), 13)
	var ticket := ParkingSites.of(core).ticket(core.record(ID), core.clock.seconds)
	assert_true(int(ticket["offen"]) > 0 and not ticket.has("anlage"), "due next time")


func test_the_buttons_need_a_car_at_the_right_place() -> void:
	if not _ready_to_run():
		return
	var core := _core()
	assert_eq(_errors(_button(core, ParkingMessage.PARKEN_EINFAHRT)).size(), 1, "on foot")
	core.handle(MobilMessage.board(3, ID, true))
	_go(core, Vector2(IN_X, -26), M.AUTO)
	assert_eq(_errors(_button(core, ParkingMessage.PARKEN_EINFAHRT)).size(), 1, "too far")
	_go(core, Vector2(IN_X, -11), M.AUTO)
	var unknown := ParkingMessage.button(ParkingMessage.PARKEN_EINFAHRT, 9, ID, "gibt es nicht")
	assert_eq(_errors(core.handle(unknown)).size(), 1, "unknown site")
	assert_eq(_errors(_button(core, ParkingMessage.PARKEN_ZAHLEN)).size(), 1, "no ticket")


func test_a_lost_connection_in_the_lane_frees_it_after_two_minutes() -> void:
	if not _ready_to_run():
		return
	var core := _core()
	_drive_in(core)
	_go(core, Vector2(OUT_X, -5), M.AUTO)
	core.leave(ID)
	ParkingDesk.tick(core, 0.1)
	core.clock.advance(125.0)
	ParkingDesk.tick(core, 0.1)
	var spot := OwnCarRules.parked_spot(core.record(ID).leben)
	assert_false(spot.is_empty(), "parked")
	assert_true(ParkingSites.of(core).native.call(&"has_bay", "own:" + ID), "in a bay")


func test_towing_ends_the_stay() -> void:
	if not _ready_to_run():
		return
	var core := _core()
	_drive_in(core)
	_leave_car(core, _bay(core, 4))
	_put_car(core, Vector2(300, 4))
	_go(core, core.record(ID).position + Vector2(1, 0), M.FUSS)
	assert_eq(_free(core), 13)
	var ticket := ParkingSites.of(core).ticket(core.record(ID), core.clock.seconds)
	assert_false(ticket.has("anlage"))


func test_ticket_and_bay_are_in_the_save() -> void:
	if not _ready_to_run():
		return
	var core := _core()
	assert_eq(ParkingDesk.save(core), {}, "nothing to save yet")
	_drive_in(core)
	_leave_car(core, _bay(core, 4))
	var data: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(core)))
	var again := ServerCore.new()
	WorldStore.apply(again, data)
	ParkingSites.of(again).place_raw([ParkingSites.entry(LOT, Transform3D.IDENTITY)])
	assert_eq(ParkingDesk.save(again), ParkingDesk.save(core))
	assert_eq(_free(again), 12)


func test_everyone_hears_of_changes_once() -> void:
	if not _ready_to_run():
		return
	var core := _core()
	var is_state := func(m: Dictionary) -> bool: return m["typ"] == ParkingMessage.PARKEN_STAND
	ParkingDesk.tick(core, 0.1)
	assert_eq(ParkingDesk.tick(core, 0.1).filter(is_state).size(), 0, "nothing new")
	core.handle(MobilMessage.board(3, ID, true))
	_go(core, Vector2(IN_X, -11), M.AUTO)
	_button(core, ParkingMessage.PARKEN_EINFAHRT)
	var news := ParkingDesk.tick(core, 0.1).filter(is_state)
	assert_eq(news.size(), 1)
	assert_eq(int(news[0]["anlagen"][0]["schranken"][0]), 1, "the barrier is up")


func test_without_sites_nothing_happens() -> void:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, ID))
	assert_eq(ParkingDesk.tick(core, 1.0), [])
	assert_eq(ParkingDesk.moved(core, core.record(ID)), [])


## Middle of bay number [param i] in the world.
func _bay(core: ServerCore, i: int) -> Vector2:
	var p: PackedFloat64Array = ParkingSites.of(core).native.call(&"bay_place", _site(core), i)
	return Vector2(p[0], p[1])
