extends "res://tests/test_case.gd"
## Cars below a bridge: the server names their level ([RoadLevels]), so that nobody sees them on
## the bridge, whether they drive there or were left standing.

const M := PlayerModeSwitch.Mode
const ANNA := "anna"
const BEN := "ben"
const FIRE := {"typ": "fire_engine", "farbe": "c02020"}
const START := Vector2(100.0, 0.0)
const LOW := 0.5
const HIGH := 7.0


## City life with a few cars, whose street lies below a second one everywhere.
func _city() -> CityLife:
	var life := CityLife.new()
	life.vehicles = VehicleTraffic.new()
	life.add_child(life.vehicles)
	var controller := TestRealCity.controller()
	life.add_child(controller)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	life.vehicles.spawn_lanes(3, LaneRouter.create(TestRealCity.lanes(), rng), controller, rng)
	var corners := PackedVector3Array()
	for y: float in [LOW, HIGH]:
		for p: Vector2 in [Vector2(0, -50), Vector2(300, -50), Vector2(300, 50), Vector2(0, 50)]:
			corners.append(Vector3(p.x, y, p.y))
	var faces := PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7])
	life.vehicles.sim.call(&"set_road", corners, faces, 0.0)
	return life


func _core(life: CityLife) -> ServerCore:
	var core := ServerCore.new()
	core.max_guests = 4
	core.city = life
	for id: String in [ANNA, BEN]:
		core.handle(GameMessage.hello(1, id, id.capitalize()))
		_go(core, START, M.FUSS)
	return core


func _go(core: ServerCore, to: Vector2, mode: int, y := NAN) -> void:
	core.tick(1.0)
	var msg := GameMessage.movement(2, ANNA, to, 0.0, mode)
	msg["haltung"] = 0
	if not is_nan(y):
		msg["hoehe"] = y
	core.handle(GameMessage.decode(GameMessage.encode(msg)))


func test_a_driving_car_below_and_on_the_bridge() -> void:
	if not LaneSim.active():
		return
	var life := _city()
	var core := _core(life)
	core.record(ANNA).borrowed_car = true
	_go(core, START, M.AUTO, LOW + 0.1)
	var fields := SwimRules.entry_fields(core.record(ANNA))
	assert_almost_eq(float(fields.get("hoehe", NAN)), LOW, 0.01, "below: the level is named")
	_go(core, START, M.AUTO, HIGH + 0.1)
	assert_false(SwimRules.entry_fields(core.record(ANNA)).has("hoehe"), "on top: nothing to say")
	_go(core, START, M.AUTO)
	assert_false(SwimRules.entry_fields(core.record(ANNA)).has("hoehe"), "older game")
	life.free()


func test_a_car_left_below_the_bridge() -> void:
	if not LaneSim.active():
		return
	var life := _city()
	var core := _core(life)
	core.handle(MobilMessage.board(3, ANNA, false, FIRE))
	_go(core, START, M.AUTO, LOW + 0.1)
	_go(core, START + Vector2(15.0, 0.0), M.AUTO, LOW + 0.1)
	_go(core, START + Vector2(17.0, 0.0), M.FUSS)
	var left := core.record(ANNA).left_car
	assert_almost_eq(float(left.get("hoehe", NAN)), LOW, 0.01, "left below")
	life.free()


func test_the_own_car_parked_below_the_bridge() -> void:
	if not OwnCarRules.available():
		return
	var save: Dictionary = OwnCarRules.settle_parked({}, Vector3.ZERO, 1).get("leben", {})
	save = OwnCarRules.board(save, Vector2.ZERO, 2)["leben"]
	var result := OwnCarRules.park_at(save, START, 0.5, START, 3)
	OwnCarRules.set_below(result, LOW)
	# Through the rules once more, as with every later change of the save.
	save = OwnCarRules.settle_parked(result["leben"], Vector3.ZERO, 4)["leben"]
	assert_almost_eq(float(OwnCarRules.parked_spot(save).get("hoehe", NAN)), LOW, 0.01)
	OwnCarRules.car(save)["x"] = START.x + 30.0
	assert_false(OwnCarRules.parked_spot(save).has("hoehe"), "towed away since")
