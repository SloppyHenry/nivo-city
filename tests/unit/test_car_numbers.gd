extends "res://tests/test_case.gd"
## Nobody gets into a car of the server's traffic without saying which one ([OwnCarDesk]), and
## what a guest starts in does not count as one.

const M := PlayerModeSwitch.Mode
const ANNA := "anna"
const CAR := {"typ": "car_micro_city", "farbe": "aa2010"}
const START := Vector2(100, 0)


func _city(count: int) -> CityLife:
	var life := CityLife.new()
	life.vehicles = VehicleTraffic.new()
	life.add_child(life.vehicles)
	var controller := TestRealCity.controller()
	life.add_child(controller)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var router := LaneRouter.create(TestRealCity.lanes(), rng)
	life.vehicles.spawn_lanes(count, router, controller, rng)
	return life


## Anna stands beside car 1 of [param life].
func _core(life: CityLife) -> ServerCore:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, ANNA, "Anna"))
	_go(core, START, M.FUSS)
	core.city = life
	var car := life.vehicles.get_node("Vehicle1") as Vehicle
	core.record(ANNA).position = car.driver.position() + Vector2(1.5, 0.0)
	return core


func _go(core: ServerCore, to: Vector2, mode: int) -> void:
	core.tick(1.0)
	core.handle(GameMessage.movement(2, ANNA, to, 0.0, mode))


## Text of the refusal, "" if she may.
func _board(core: ServerCore, again: bool, number := -1) -> String:
	var ask := MobilMessage.board(3, ANNA, false, CAR, again, number)
	for msg: Dictionary in core.handle(GameMessage.decode(GameMessage.encode(ask))):
		if msg["typ"] == GameMessage.FEHLER:
			assert_eq(msg["code"], TakenTraffic.ERR_GONE)
			return str(msg["text"])
	return ""


func test_a_car_without_a_number_is_refused() -> void:
	var life := _city(3)
	var core := _core(life)
	for again: bool in [false, true]:
		assert_eq(_board(core, again), TakenTraffic.UNKNOWN_TEXT)
	assert_eq(core.record(ANNA).taken_car, {})
	assert_eq(life.vehicles.vehicles.size(), 3)
	core.city = null
	assert_eq(_board(core, false), "", "without a traffic as before")
	life.free()


func test_back_into_the_car_left_standing() -> void:
	var life := _city(3)
	var core := _core(life)
	var me := core.record(ANNA)
	assert_eq(_board(core, true, 1), "")
	_go(core, me.position, M.AUTO)
	assert_eq(_board(core, true), "", "out and in again before the server noticed")
	assert_eq(me.taken_car.get(TakenCar.NUMBER), 1)
	_go(core, me.position, M.AUTO)
	_go(core, me.position, M.FUSS)
	assert_eq(me.left_car.get(TakenCar.NUMBER), 1)
	assert_eq(_board(core, false), TakenTraffic.UNKNOWN_TEXT, "another car")
	var here := me.position
	me.position += Vector2(60, 0)
	assert_eq(_board(core, true), TakenTraffic.UNKNOWN_TEXT, "far from it")
	me.position = here
	assert_eq(_board(core, true), "")
	assert_eq(me.taken_car.get(TakenCar.NUMBER), 1)
	life.free()


func test_the_car_a_guest_starts_in_goes_with_getting_out() -> void:
	var world := Node3D.new()
	var life := _city(3)
	world.add_child(life)
	var drive := DriveController.new()
	var camera := DebugCamera.new()
	var view := SubViewport.new()
	var modes := PlayerModeSwitch.new()
	drive.setup(camera, life, view)
	var was := GameContext.net_mode
	for guest: bool in [true, false]:
		GameContext.net_mode = GameContext.Net.JOIN if guest else GameContext.Net.NONE
		var ok := BuildPlayer.car_at({"pos": START, "dir": Vector2(0, 1)}, life, drive, modes)
		assert_true(ok and drive.car != null)
		assert_eq(life.vehicles.vehicles.size(), 3 if guest else 2, "guest: %s" % guest)
		assert_eq(drive.number < 0, guest)
		drive.release(false)
		assert_eq(drive.parked == null, guest, "guest: %s" % guest)
	GameContext.net_mode = was
	for n: Node in [modes, drive, camera, view, world]:
		n.free()
