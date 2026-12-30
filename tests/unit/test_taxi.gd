extends "res://tests/test_case.gd"
## Taxis: stands, price, paid ride on the server, the mode and the AI car count.

const Mobil := preload("res://tests/unit/test_mobil.gd")
const M := PlayerModeSwitch.Mode
const ID := "lokal"


func _core() -> ServerCore:
	var core := ServerCore.new()
	core.mobil = MobilNet.of(Mobil._graph())
	core.handle(GameMessage.hello(1, ID))
	return core


## Puts the player on foot at [param at] (first report: no distance check).
static func _stand(core: ServerCore, at: Vector2) -> void:
	core.tick(1.0)
	core.handle(GameMessage.movement(2, ID, at, 0.0, M.FUSS))


static func _of(out: Array[Dictionary], type: String) -> Array[Dictionary]:
	return out.filter(func(m: Dictionary) -> bool: return m["typ"] == type)


func test_stands_wait_beside_the_road() -> void:
	if not TaxiTrip.available():
		return
	var stands := MobilNet.of(Mobil._graph()).taxi_stands()
	assert_true(stands.size() >= 1, "at least one stand")
	for s: Dictionary in stands:
		assert_eq((s["plaetze"] as Array).size(), 3, "three taxis in a row")


func test_offer_names_the_price_without_paying() -> void:
	if not TaxiTrip.available():
		return
	var core := _core()
	_stand(core, Vector2(100, 6))
	var cash := core.record(ID).wallet.cash
	var out := core.handle(MobilMessage.taxi_offer(3, ID, 400, 300))
	var offer: Dictionary = _of(out, MobilMessage.TAXI_PREIS)[0]["angebot"]
	assert_true(int(offer["meter"]) > 500, "along the streets")
	assert_eq(int(offer["preis"]), core.taxi.fare(int(offer["meter"])))
	for key: String in ["punkte", "spuren", "rand"]:
		assert_false(offer.has(key), "the offer carries no way")
	assert_eq(core.record(ID).wallet.cash, cash, "nothing booked yet")


func test_ride_is_paid_and_carries_the_route() -> void:
	if not TaxiTrip.available():
		return
	var core := _core()
	_stand(core, Vector2(100, 6))
	var cash := core.record(ID).wallet.cash
	var out := core.handle(MobilMessage.taxi_ride(3, ID, 400, 300, "Ecke"))
	var ride: Dictionary = _of(out, MobilMessage.TAXI_LOS)[0]["fahrt"]
	assert_true((ride["punkte"] as Array).size() >= 2)
	assert_eq((ride["spuren"] as Array).size(), (ride["punkte"] as Array).size(), "lane per point")
	assert_true(float(ride["rand"]) > 0.0, "stops at the kerb")
	var first: Array = ride["punkte"][0]
	assert_true(absf(float(first[1])) < 0.5, "starts on the roadway, not where the player stands")
	assert_eq(str(ride["ziel"]["name"]), "Ecke")
	assert_eq(core.record(ID).wallet.cash, cash - int(ride["preis"]))
	assert_eq(_of(out, GameMessage.GELD_GEAENDERT).size(), 1)


func test_ride_is_refused_without_cash_far_from_the_road_or_in_a_car() -> void:
	if not TaxiTrip.available():
		return
	var far := _core()
	_stand(far, Vector2(100, 150))
	var out := far.handle(MobilMessage.taxi_ride(3, ID, 400, 300))
	assert_eq(str(out[0]["text"]), TaxiDesk.KERB_TEXT)
	var core := _core()
	_stand(core, Vector2(100, 6))
	var wallet := core.record(ID).wallet
	wallet.book(-wallet.cash, "test", 0.0)
	out = core.handle(MobilMessage.taxi_ride(3, ID, 400, 300))
	assert_true(str(out[0]["text"]).begins_with("Dafür reicht"), str(out[0]["text"]))
	core.taxi.enabled = false
	out = core.handle(MobilMessage.taxi_offer(3, ID, 400, 300))
	assert_eq(str(out[0]["text"]), TaxiDesk.OFF_TEXT)


func test_tariff_takes_admin_values_within_limits() -> void:
	var t := TaxiTariff.new()
	t.apply({"taxi": false, "taxi_grundpreis": 9, "taxi_meter_je_cr": 100})
	assert_false(t.enabled)
	assert_eq(t.fare(250), 9 + 3)
	t.apply({"taxi_grundpreis": -1, "taxi_meter_je_cr": 3})
	assert_eq([t.base, t.per_cr], [9, 100], "wrong values stay out")


func test_taxi_mode_moves_like_a_car_and_saves_as_on_foot() -> void:
	assert_eq(MovementRules.max_speed(M.TAXI), CarPhysics.MAX_SPEED)
	var spot := ServerSections.spot({"x": 1.0, "z": 2.0, "yaw": 0.0, "modus": M.TAXI})
	assert_eq(int(spot["modus"]), M.FUSS)


func test_cars_follow_the_lane_length() -> void:
	VehicleTraffic.car_limit = 0
	var per := VehicleTraffic.LANE_M_PER_CAR
	assert_eq(VehicleTraffic.count_for_lanes(per * 100.0, 400, 1.0), 100)
	assert_eq(VehicleTraffic.count_for_lanes(per * 100.0, 400, 0.5), 50)
	assert_eq(VehicleTraffic.count_for_lanes(per * 1000.0, 400, 1.0), 400, "the limit holds")
	assert_eq(VehicleTraffic.count_for_lanes(per * 1000.0, 400, 0.5), 200, "half of the limit")
	VehicleTraffic.car_limit = 30
	assert_eq(VehicleTraffic.count_for_lanes(per * 100.0, 400, 1.0), 30, "admin limit")
	VehicleTraffic.car_limit = 0


func test_stand_taxis_keep_clear_of_trees() -> void:
	var slots: Array = [{"x": 0.0, "z": 0.0, "yaw": 0.0}, {"x": 0.0, "z": -6.5, "yaw": 0.0}]
	var half := Vector2(2.4, 0.95)
	var tree := PackedVector2Array([Vector2(0.7, -6.5)])
	assert_true(TaxiView.blocked(Vector2(0, -6.5), 0.0, tree, half), "the tree is in the way")
	var shift := TaxiView.best_shift(slots, tree, half)
	assert_true(absf(shift) >= 2.0, "the row moves along the kerb: %s" % shift)
	for slot: Dictionary in slots:
		var at := Vector2(float(slot["x"]), float(slot["z"]) + shift)
		assert_false(TaxiView.blocked(at, 0.0, tree, half))


func test_offer_line_reads_well() -> void:
	assert_eq(TaxiMap.offer_text({"meter": 2340, "preis": 15}), "2,3 km · 15 Gelt")


func test_ai_cars_see_taxis_and_the_player_car() -> void:
	var traffic := VehicleTraffic.new()
	var taxi := Node3D.new()
	var player := Node3D.new()
	taxi.position = Vector3(10, 0, 5)
	player.position = Vector3(-3, 0, 1)
	traffic.obstacle = player
	traffic.local_obstacles = [taxi]
	traffic.extra_obstacles = [Vector2(7, 7)]
	var pts := traffic.obstacle_points()
	assert_eq(pts.size(), 3)
	assert_true(pts.has(Vector2(10, 5)), "the taxi blocks the AI")
	taxi.visible = false
	assert_eq(traffic.obstacle_points().size(), 2, "a taxi out on a ride is not at the stand")
	for n: Node in [traffic, taxi, player]:
		n.free()


func test_taxi_ignores_cars_the_mirror_has_hidden() -> void:
	var trip := TaxiTrip.new()
	trip.car = PlayerCar.new()
	trip.car.physics = CarPhysics.new()
	var other := Vehicle.new()
	other.position = Vector3(0, 0, 8)
	var cars: Array[Vehicle] = [other]
	assert_true(trip.free_ahead(cars) < 10.0, "a shown car ahead blocks")
	other.visible = false
	assert_eq(trip.free_ahead(cars), INF, "a car hidden on a guest does not")
	other.free()
	trip.car.free()


## Reports [param at] in [param mode] after half a second; true if the server takes it.
static func _report(core: ServerCore, at: Vector2, mode: int) -> bool:
	core.tick(0.5)
	core.handle(GameMessage.movement(9, ID, at, 0.0, mode))
	var player := core.record(ID)
	return player.position.is_equal_approx(at) and player.mode == mode


func test_taxi_mode_needs_a_paid_ride() -> void:
	if not TaxiTrip.available():
		return
	var core := _core()
	core.local_free_jumps = false
	_stand(core, Vector2(100, 6))
	assert_false(_report(core, Vector2(100, 6), M.TAXI), "not even standing still")
	assert_false(_report(core, Vector2(108, 6), M.TAXI), "nor driving off")


func test_taxi_mode_ends_with_the_paid_metres() -> void:
	if not TaxiTrip.available():
		return
	var core := _core()
	core.local_free_jumps = false
	_stand(core, Vector2(100, 6))
	var out := core.handle(MobilMessage.taxi_ride(3, ID, 160, 0))
	var paid := int(_of(out, MobilMessage.TAXI_LOS)[0]["fahrt"]["meter"])
	var allowed := MobilNet.taxi_allowance(paid)
	assert_true(allowed > paid, "room for lanes and the kerb")
	var x := 100.0
	while x + 8.0 < 100.0 + allowed:
		x += 8.0
		assert_true(_report(core, Vector2(x, 6), M.TAXI), "paid up to %.0f" % x)
	assert_false(_report(core, Vector2(x + 9.0, 6), M.TAXI), "beyond the paid ride")


func test_getting_out_ends_the_paid_ride() -> void:
	if not TaxiTrip.available():
		return
	var core := _core()
	core.local_free_jumps = false
	_stand(core, Vector2(100, 6))
	core.handle(MobilMessage.taxi_ride(3, ID, 400, 300))
	assert_true(_report(core, Vector2(108, 6), M.TAXI), "riding")
	assert_true(_report(core, Vector2(110, 6), M.FUSS), "got out")
	assert_false(_report(core, Vector2(112, 6), M.TAXI), "the rest of the ride is gone")


func test_other_players_see_a_taxi_rider_in_a_taxi() -> void:
	var other := RemotePlayer.new()
	other.setup("ben", "Ben")
	other.mode = M.TAXI
	other._show_car(true)
	assert_eq(other.car_model.model.typ, TaxiLook.TYPE, "the taxi model")
	assert_true(other.car.get_node_or_null("TaxiSchild") != null, "with the roof sign")
	other.mode = M.AUTO
	other._show_car(true)
	assert_true(other.car.get_node_or_null("TaxiSchild") == null, "their own car again")
	other.mode = M.FUSS
	other._show_car(false)
	assert_false(other.car.visible)
	other.free()
