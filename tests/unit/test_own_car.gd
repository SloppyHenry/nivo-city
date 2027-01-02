extends "res://tests/test_case.gd"
## The own car on the server (Roadmap phase 16, [OwnCarDesk]): it gets a kerb spot, only the
## owner close by gets in, a borrowed car leaves it alone, parking keeps the facing, the others
## learn where it stands, the tow service brings it back.

const M := PlayerModeSwitch.Mode
const ID := "lokal"
const GUEST := "besuch"
const TestMobil := preload("res://tests/unit/test_mobil.gd")


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.mobil = MobilNet.of(TestMobil._graph())
	core.handle(GameMessage.hello(1, ID))
	return core


## Walks or drives in steps the movement check accepts.
func _go(core: ServerCore, to: Vector2, mode: int, who := ID) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var player := core.record(who)
	var from := player.position if player.has_position else to
	var step := 20.0 if mode == M.AUTO else 4.0
	var steps := maxi(1, ceili(from.distance_to(to) / step))
	for i: int in range(1, steps + 1):
		core.tick(1.0)
		var at := from.lerp(to, float(i) / steps)
		out.append_array(core.handle(GameMessage.movement(2, who, at, 0.0, mode)))
	return out


static func _spot(core: ServerCore) -> Dictionary:
	return OwnCarRules.parked_spot(core.record(ID).leben)


static func _at(spot: Dictionary) -> Vector2:
	return Vector2(float(spot["x"]), float(spot["z"]))


static func _errors(out: Array[Dictionary]) -> Array[Dictionary]:
	return out.filter(func(m: Dictionary) -> bool: return m["typ"] == GameMessage.FEHLER)


func _ready_core() -> ServerCore:
	var core := _core()
	_go(core, Vector2(100, 0), M.FUSS)
	return core


func test_a_new_car_gets_a_kerb_spot() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var spot := _spot(_ready_core())
	assert_false(spot.is_empty(), "parked after the first step")
	assert_almost_eq(absf(float(spot["z"])), 4.0 + 0.1, 0.11, "at the kerb of the street")
	assert_true(_at(spot).distance_to(Vector2(100, 0)) < OwnCarRules.TOW_RANGE, "nearby")


## The map changed: a house stands where the car was left.
func test_a_parked_car_in_a_house_comes_to_the_kerb_once() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	var house := FootprintGrid.new()
	house.add(
		PackedVector2Array([Vector2(60, 20), Vector2(90, 20), Vector2(90, 40), Vector2(60, 40)])
	)
	core.walls = house
	var inside := Vector2(75, 22)
	var player := core.record(ID)
	player.leben = OwnCarRules.resettle(player.leben, Vector3(inside.x, inside.y, 1.0), 0)["leben"]
	assert_eq(_at(_spot(core)), inside)
	player.car_checked = false
	_go(core, Vector2(104, 0), M.FUSS)
	var spot := _spot(core)
	assert_false(
		ParkedSpotFilter.in_house(house, _at(spot), float(spot["yaw"])), "out of the house"
	)
	assert_almost_eq(absf(float(spot["z"])), 4.1, 0.11, "at the kerb")
	assert_true(_at(spot).distance_to(inside) < 40.0, "near where it was")
	_go(core, Vector2(108, 0), M.FUSS)
	assert_eq(_at(_spot(core)), _at(spot), "stays there")


func test_without_a_kerb_the_car_keeps_off_doorways() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _core()
	core.walls = FootprintGrid.new()
	var all := PackedVector2Array()
	for c: Dictionary in core.mobil.kerb_spots(OwnCarRules.PARK_SEED):
		all.append(Vector2(float(c["x"]), float(c["z"])))
	core.mobil.set_kerb_blocked(all)
	var door := PackedVector2Array(
		[Vector2(104, -3), Vector2(108, -3), Vector2(108, 3), Vector2(104, 3)]
	)
	core.mobil.kept_free = [door]
	_go(core, Vector2(100, 0), M.FUSS)
	var spot := _spot(core)
	var car := ParkedSpotFilter.outline(_at(spot), float(spot["yaw"]))
	assert_true(Geometry2D.intersect_polygons(car, door).is_empty(), str(spot))


func test_two_new_cars_do_not_share_a_spot() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	core.handle(GameMessage.hello(3, GUEST))
	_go(core, Vector2(100, 0), M.FUSS, GUEST)
	var other := OwnCarRules.parked_spot(core.record(GUEST).leben)
	assert_false(other.is_empty())
	assert_true(_at(other).distance_to(_at(_spot(core))) > 5.0, "one behind the other")


func test_only_close_by_the_owner_gets_in() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	var car := _at(_spot(core))
	_go(core, car + Vector2(30, 0), M.FUSS)
	var far := core.handle(MobilMessage.board(3, ID, true))
	assert_eq(_errors(far).size(), 1, "too far away")
	assert_eq(str(_errors(far)[0]["code"]), OwnCarDesk.ERR_CAR)
	_go(core, car + Vector2(2, 3), M.FUSS)
	assert_eq(_errors(core.handle(MobilMessage.board(4, ID, true))).size(), 0, "close by")
	assert_true(_spot(core).is_empty(), "driven now")
	assert_false(core.record(ID).borrowed_car)


## The client reports its last step on foot after the message that it got in: the car must not
## be parked again (the others would see it twice).
func test_a_late_step_on_foot_does_not_park_the_driven_car() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	var car := _at(_spot(core))
	_go(core, car, M.FUSS)
	core.handle(MobilMessage.board(3, ID, true))
	_go(core, car, M.FUSS)
	_go(core, car, M.AUTO)
	assert_true(_spot(core).is_empty(), "driven, not parked")
	core.handle(MobilMessage.leave_car(4, ID, car, 0.0))
	_go(core, car, M.FUSS)
	assert_false(_spot(core).is_empty(), "parked again")
	core.handle(MobilMessage.board(5, ID, false))
	_go(core, car, M.FUSS)
	_go(core, car, M.AUTO)
	assert_true(core.record(ID).borrowed_car, "still the borrowed one")


## Got in by word only: after a few steps on foot the car stands again.
func test_a_player_who_walks_on_did_not_get_in() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	var car := _at(_spot(core))
	_go(core, car, M.FUSS)
	core.handle(MobilMessage.board(3, ID, true))
	_go(core, car + Vector2(40, 0), M.FUSS)
	assert_false(_spot(core).is_empty())


func test_a_borrowed_car_leaves_the_own_car_alone() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	var before := _spot(core)
	core.handle(MobilMessage.board(3, ID, false))
	_go(core, Vector2(100, 0), M.AUTO)
	_go(core, Vector2(380, 0), M.AUTO)
	_go(core, Vector2(382, 3), M.FUSS)
	assert_eq(_spot(core), before, "the own car stays where it was")
	_go(core, Vector2(384, 3), M.FUSS)
	assert_false(core.record(ID).borrowed_car, "forgotten once out")


func test_parking_keeps_place_and_facing_and_others_see_it() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	core.handle(GameMessage.hello(1, GUEST, "Besuch"))
	_go(core, Vector2(300, 10), M.FUSS, GUEST)
	var car := _at(_spot(core))
	_go(core, car, M.FUSS)
	core.handle(MobilMessage.board(3, ID, true))
	_go(core, car, M.AUTO)
	_go(core, Vector2(250, 0), M.AUTO)
	var left := core.handle(MobilMessage.leave_car(4, ID, Vector2(250, 0.5), 1.25))
	assert_eq(_errors(left).size(), 0)
	_go(core, Vector2(250, 3), M.FUSS)
	var spot := _spot(core)
	assert_almost_eq(float(spot["x"]), 250.0, 0.01)
	assert_almost_eq(float(spot["yaw"]), 1.25, 0.001, "facing kept")
	var told := core.tick(0.1).filter(
		func(m: Dictionary) -> bool: return m["typ"] == GameMessage.PROFIL and m["id"] == ID
	)
	assert_true(told.size() >= 1, "the guest hears about it")
	assert_almost_eq(float(told[-1]["geparkt"]["x"]), 250.0, 0.01)
	assert_eq(GameMessage.problem(told[-1]), "", "valid profile message")


func test_parking_far_from_the_last_position_is_refused() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	var car := _at(_spot(core))
	_go(core, car, M.FUSS)
	core.handle(MobilMessage.board(3, ID, true))
	var out := core.handle(MobilMessage.leave_car(4, ID, car + Vector2(200, 0), 0.0))
	assert_eq(_errors(out).size(), 1, "no jumps")


func test_tow_service_brings_the_car_and_costs() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	var near := core.handle(MobilMessage.simple(MobilMessage.AUTO_HOLEN, 3, ID))
	assert_eq(_errors(near).size(), 1, "already close")
	_go(core, Vector2(400, 300), M.FUSS)
	var cash := core.record(ID).wallet.cash
	var out := core.handle(MobilMessage.simple(MobilMessage.AUTO_HOLEN, 4, ID))
	assert_eq(_errors(out).size(), 0, str(out))
	assert_eq(core.record(ID).wallet.cash, cash - OwnCarRules.tow_price(), "paid")
	assert_true(_at(_spot(core)).distance_to(Vector2(400, 300)) < OwnCarRules.TOW_RANGE)


func test_messages_are_valid() -> void:
	for msg: Dictionary in [
		MobilMessage.board(1, ID, true),
		MobilMessage.leave_car(2, ID, Vector2(1, 2), 0.5),
		MobilMessage.simple(MobilMessage.AUTO_HOLEN, 3, ID),
	]:
		assert_eq(GameMessage.problem(msg), "", str(msg))
		assert_true(OwnCarDesk.handles(str(msg["typ"])))


## Saving and loading the world keeps where the own car stands and its facing; a reconnect
## finds it there (the game places it from the snapshot, [OwnCar.show_state]).
func test_the_car_keeps_its_place_over_saving() -> void:
	if not OwnCarRules.available() or not MobilNet.available():
		return
	var core := _ready_core()
	var car := _at(_spot(core))
	_go(core, car, M.FUSS)
	core.handle(MobilMessage.board(3, ID, true))
	_go(core, Vector2(300, 0), M.AUTO)
	core.handle(MobilMessage.leave_car(4, ID, Vector2(300, 0), -0.5))
	_go(core, Vector2(300, 3), M.FUSS)
	var stored: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(core)))
	var next := ServerCore.new()
	next.mobil = core.mobil
	WorldStore.apply(next, stored)
	next.handle(GameMessage.hello(5, ID))
	var spot := _spot(next)
	assert_almost_eq(float(spot["x"]), 300.0, 0.01, "same place")
	assert_almost_eq(float(spot["yaw"]), -0.5, 0.001, "same facing")
	_go(next, Vector2(10, 0), M.FUSS)
	assert_almost_eq(float(_spot(next)["x"]), 300.0, 0.01, "not moved by the first step")


## Without a kerb spot the car waits beside the player, but never in a house.
func test_without_a_kerb_spot_the_car_stays_out_of_houses() -> void:
	if not OwnCarRules.available() or not ClassDB.class_exists(BuildingSnap.NATIVE):
		return
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, ID))
	core.walls = FootprintGrid.new()
	core.walls.add(ParkPlanner.rect_polygon(Rect2(102.0, -10.0, 20.0, 20.0)))
	_go(core, Vector2(100, 0), M.FUSS)
	var at := _at(_spot(core))
	var car := OwnCarDesk.CAR_ROOM
	car.position += at
	assert_false(core.walls.overlaps(ParkPlanner.rect_polygon(car)), "im Haus: %v" % at)
	assert_true(at.distance_to(Vector2(100, 0)) < OwnCarDesk.ASIDE_REACH, "in der Nähe: %v" % at)
