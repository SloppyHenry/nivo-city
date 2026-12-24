extends "res://tests/test_case.gd"
## Cars taken over from the traffic as others see them ([TakenCar]): reported when getting in,
## checked by the server, passed on while driven and while left standing, also to late joiners.

const M := PlayerModeSwitch.Mode
const ANNA := "anna"
const BEN := "ben"
const CARL := "carl"
const FIRE := {"typ": "emg_fire_truck", "farbe": "aa2010"}
const START := Vector2(100, 0)


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.max_guests = 4
	for id: String in [ANNA, BEN]:
		core.handle(GameMessage.hello(1, id, id.capitalize()))
		_go(core, START, M.FUSS, id)
	core.tick(0.2)
	return core


func _go(core: ServerCore, to: Vector2, mode: int, who := ANNA, yaw := 0.0) -> void:
	core.tick(1.0)
	core.handle(GameMessage.movement(2, who, to, yaw, mode))


## Anna drives off in [param wagen] and gets out 15 m on, facing 0.5.
func _ride(core: ServerCore, wagen: Dictionary) -> void:
	core.handle(_wire(MobilMessage.board(3, ANNA, false, wagen)))
	_go(core, START, M.FUSS)  # a report from before getting in arrives late
	_go(core, START, M.AUTO)
	_go(core, START + Vector2(15, 0), M.AUTO, ANNA, 0.5)


## As it arrives over the network.
static func _wire(msg: Dictionary) -> Dictionary:
	return GameMessage.decode(GameMessage.encode(msg))


## Ben's last message of [param type] about Anna from [param out].
static func _about(out: Array[Dictionary], type: String, to := BEN) -> Dictionary:
	var found := {}
	for msg: Dictionary in out:
		if msg["typ"] == type and msg["spieler_id"] == to:
			if type == GameMessage.MITSPIELER:
				for e: Dictionary in msg["liste"]:
					found = e if e["id"] == ANNA else found
			elif msg["id"] == ANNA:
				found = _wire(msg)
	return found


func test_others_learn_type_and_paint_while_driving() -> void:
	var core := _core()
	_ride(core, FIRE)
	var entry := _about(core.tick(0.2), GameMessage.MITSPIELER)
	assert_eq(entry.get("wagen", {}), FIRE)
	assert_eq(RemotePlayers.clean(entry)["taken"], FIRE, "usable for the display")


func test_left_standing_and_seen_by_late_joiners() -> void:
	var core := _core()
	_ride(core, FIRE)
	core.tick(0.2)
	_go(core, START + Vector2(17, 0), M.FUSS)
	var out := core.tick(0.2)
	assert_false(_about(out, GameMessage.MITSPIELER).has("wagen"), "on foot again")
	var spot: Dictionary = _about(out, GameMessage.PROFIL)["geparkt"]["fremd"]
	assert_eq(TakenCar.clean(spot), FIRE)
	assert_almost_eq(float(spot["x"]), 115.0, 0.01, "where it was last driven")
	assert_almost_eq(float(spot["yaw"]), 0.5, 0.001, "facing kept")
	core.handle(GameMessage.hello(1, CARL, "Carl"))
	var late := _about(core.tick(0.2), GameMessage.PROFIL, CARL)
	assert_eq(late["geparkt"]["fremd"], spot, "late joiner")


func test_gone_when_driven_again_or_when_the_player_leaves() -> void:
	var core := _core()
	_ride(core, FIRE)
	_go(core, START + Vector2(17, 0), M.FUSS)
	core.tick(0.2)
	core.handle(_wire(MobilMessage.board(4, ANNA, false, FIRE, true)))
	var out := core.tick(0.2)
	assert_false(_about(out, GameMessage.PROFIL).get("geparkt", {}).has("fremd"), "driven")
	_go(core, START + Vector2(17, 0), M.AUTO)
	_go(core, START + Vector2(18, 0), M.FUSS)
	core.tick(0.2)
	core.leave(ANNA)
	var last := _about(core.tick(0.2), GameMessage.PROFIL)
	assert_false(last.is_empty(), "the others hear about it")
	assert_false(last.has("geparkt"), "nothing of hers is left standing")


func test_the_server_takes_no_nonsense() -> void:
	for bad: Dictionary in [
		{"typ": "air_airliner", "farbe": "ffffff"},
		{"typ": "trailer_boat", "farbe": "ffffff"},
		{"typ": "../../x", "farbe": "ffffff"},
		{"typ": "emg_fire_truck", "farbe": "rot"},
		{"typ": 7, "farbe": "ffffff"},
		{"typ": "emg_fire_truck"},
	]:
		assert_eq(TakenCar.clean(bad), {}, str(bad))
	var core := _core()
	_ride(core, {"typ": "ship_oil_tanker", "farbe": "ffffff"})
	assert_false(_about(core.tick(0.2), GameMessage.MITSPIELER).has("wagen"))


func test_every_type_of_the_traffic_is_allowed() -> void:
	for n: int in 400:
		assert_true(TakenCar.allowed(VehicleModels.ai_type_for(n)), VehicleModels.ai_type_for(n))


func test_long_vehicles_get_boxes_along_their_length() -> void:
	assert_eq(TakenCar.boxes({}, Vector2(3, 4), 0.7), [Vector3(3, 4, 0.7)] as Array[Vector3])
	var bus := TakenCar.boxes({"typ": "bus_city_normal"}, Vector2.ZERO, PI / 2.0)
	assert_eq(bus.size(), 3)
	assert_almost_eq(bus[0].x, 3.8, 0.1, "along the facing")
	assert_almost_eq(bus[0].y, 0.0, 0.001)


func test_the_figure_drives_what_was_taken_over() -> void:
	var figure := RemotePlayer.new()
	figure.setup(ANNA, "Anna")
	figure.mode = M.AUTO
	figure.taken = FIRE
	figure.buffer.add(0.0, Vector2.ZERO, 0.0)
	figure.advance(0.0, 0.1)
	assert_eq(figure.car_model.model.typ, &"emg_fire_truck")
	figure.taken = {}
	figure.advance(0.0, 0.1)
	assert_eq(figure.car_model.model.typ, VehicleModels.PLAYER_TYPE, "their own car again")
	figure.free()


func test_standing_cars_of_others_own_and_taken_over() -> void:
	var cars := RemoteParkedCars.new()
	var fire := FIRE.merged({"x": 20.0, "z": 0.0, "yaw": 0.0})
	cars.set_spot(ANNA, {"x": 0.0, "z": 0.0, "yaw": 0.0, "fremd": fire})
	assert_eq(cars.boxes_near(Vector2(20, 0)).size(), 2, "the fire engine is two boxes long")
	assert_eq(cars.points().size(), 3)
	cars.keep_only([{"id": ANNA}])
	assert_eq(cars.points().size(), 3)
	cars.set_spot(ANNA, {"fremd": FIRE.merged({"typ": "car_minivan", "x": 5.0, "z": 5.0}, true)})
	assert_eq(
		cars.points().size(), TakenCar.boxes({"typ": "car_minivan"}, Vector2.ZERO, 0.0).size()
	)
	cars.set_spot(ANNA, {})
	assert_eq(cars.points().size(), 0)
	cars.free()
