extends "res://tests/test_case.gd"
## Wading, swimming, diving and getting out ([AvatarSwim]), cars in the water ([CarWater]),
## swimmers over the network ([SwimRules], [MovementExtras], [RemoteSwim]) and pets
## ([PetWater]), on a city river: 40 m wide along x, bank at z = ±20, level −0.2.

const DT := 1.0 / 60.0


## No streets: the bed in the water, flat land beside it.
class Shore:
	extends RoadHeight

	func height_at(_x: float, _z: float, _near: float = INF) -> float:
		return NAN

	func ground_at(x: float, z: float) -> float:
		var w := WaterQuery.at(Vector2(x, z))
		return w.bed if w.wet() else 0.0


func before_each() -> void:
	WaterQuery.use_city(
		{"rivers": [{"width": 40, "points": [[-500, 0, 10], [500, 0, 9]]}], "lakes": []}, 8.0
	)


func after_each() -> void:
	WaterQuery.reset()


func _ground(x: float, z: float, _near: float) -> float:
	var w := WaterQuery.at(Vector2(x, z))
	return w.bed if w.wet() else 0.0


## Figure without a scene: [member AvatarController.ground] from the water lookup.
func _figure(at: Vector2, yaw: float) -> AvatarController:
	var a := AvatarController.new()
	a.ground = _ground
	a.swim.ground = _ground
	a.place(at, yaw)
	return a


func _walk(a: AvatarController, dir: Vector2, secs: float, keys := {}, run := false) -> void:
	a.swim_keys = keys
	for i: int in int(secs / DT):
		a.last_position = a.position
		a.step(DT, dir, run)


func test_native_present() -> void:
	assert_true(AvatarSwim.available(), "SwimNative geladen")
	assert_true(CarWater.available(), "CarWaterNative geladen")


func test_walks_in_wades_then_swims_at_the_surface() -> void:
	var a := _figure(Vector2(0, 30), PI)
	_walk(a, Vector2(0, -1), 6.0)
	assert_eq(a.swim.posture, AvatarSwim.Posture.WADE, "am Ufer waten: z=%.1f" % a.position.z)
	assert_true(a.swim.speed(AvatarController.WALK_SPEED, false) < AvatarController.WALK_SPEED)
	_walk(a, Vector2(0, -1), 12.0)
	assert_eq(a.swim.posture, AvatarSwim.Posture.SWIM, "tief: schwimmen")
	assert_almost_eq(a.position.y, -0.2 - AvatarSwim.FLOAT, 0.02, "Füße unter dem Spiegel")
	assert_false(a.swim.can_jump(), "kein Sprung beim Schwimmen")
	a.free()


func test_dives_and_comes_up_by_itself() -> void:
	var a := _figure(Vector2(0, 0), 0.0)
	_walk(a, Vector2.ZERO, 3.0)
	assert_eq(a.swim.posture, AvatarSwim.Posture.SWIM)
	_walk(a, Vector2.ZERO, 3.0, {"down": true})
	assert_eq(a.swim.posture, AvatarSwim.Posture.DIVE)
	assert_true(a.position.y < -1.5, "abgetaucht: %.2f" % a.position.y)
	_walk(a, Vector2.ZERO, 15.0)
	assert_eq(a.swim.posture, AvatarSwim.Posture.SWIM, "von selbst wieder oben")
	a.free()


func test_flow_pushes_a_swimmer_downstream() -> void:
	var a := _figure(Vector2(0, 0), 0.0)
	_walk(a, Vector2.ZERO, 5.0)
	assert_true(a.position.x > 0.3, "abgetrieben: %.2f" % a.position.x)
	a.free()


func test_walks_out_on_the_gentle_shore() -> void:
	var a := _figure(Vector2(0, 0), 0.0)
	_walk(a, Vector2(0, 1), 25.0)
	assert_eq(a.swim.posture, AvatarSwim.Posture.DRY, "draußen: z=%.1f" % a.position.z)
	assert_almost_eq(a.position.y, 0.0, 0.001)
	a.free()


func test_stuck_swimmer_gets_help_to_the_shore() -> void:
	var a := _figure(Vector2(0, 0), 0.0)
	_walk(a, Vector2.ZERO, 2.0)
	var spot: Variant = null
	for i: int in int(5.0 / DT):
		spot = a.swim.watch(0.0, Vector2(0, -1), false, a.position, DT)
	assert_true(a.swim.help_offered, "Hilfe angeboten")
	for i: int in int(1.5 / DT):
		spot = a.swim.watch(0.0, Vector2(0, -1), true, a.position, DT)
		if spot != null:
			break
	assert_true(spot is Vector3, "Hilfe bringt ans Ufer")
	assert_false(WaterQuery.at(spot as Vector3).wet(), "trockener Platz")
	a.free()


func test_pull_up_rule_and_bridge_overhead() -> void:
	assert_eq(ClassDB.class_call_static(AvatarSwim.NATIVE, &"exit", 2, -1.5, -0.2, 1.6, false), 2)
	assert_eq(ClassDB.class_call_static(AvatarSwim.NATIVE, &"exit", 2, -1.5, -0.2, 2.4, false), 0)


func test_car_slows_in_the_shallows_and_sinks_in_deep_water() -> void:
	var car := PlayerCar.new()
	var lots: Array[Rect2] = []
	car.setup(NeonPalette.NEON_CYAN, lots, 1000.0)
	car.road = Shore.new()
	car.place(Vector2(0, 18.0), PI)
	car.physics.speed = CarPhysics.MAX_SPEED
	car.water.after_drive(DT)
	assert_true(car.physics.speed < CarPhysics.MAX_SPEED * 0.8, "im Flachen gebremst")
	assert_false(car.water.engine_dead(), "Motor läuft noch")
	car.place(Vector2(0, 0), PI)
	for i: int in int(4.0 / DT):
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.water.engine_dead(), "Motor aus")
	for i: int in int(30.0 / DT):
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.water.wants_out, "Fahrer will raus")
	assert_true(car.water.plunge.rests(), "gesunken")
	assert_false(car.water.plunge.lit, "Licht aus")
	assert_true(
		car.position.y < WaterQuery.at(car.position).level - 1.5,
		"auf dem Grund: %.2f" % car.position.y
	)
	car.drive(DT, 0.0, 0.0, false)
	assert_true(car.water.plunge.rests(), "liegt weiter still")
	car.drive(DT, 1.0, 0.0, false)
	assert_false(car.water.plunge.rests(), "Gas weckt es")
	for i: int in int(3.0 / DT):
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.water.plunge.rests(), "liegt wieder still")
	car.place(Vector2(0, 40), 0.0)
	assert_false(car.water.engine_dead(), "abgeschleppt: wieder trocken")
	assert_eq(car.water.plunge, null, "nichts vom Ruhen übrig")
	for i: int in int(2.0 / DT):
		car.drive(DT, 1.0, 0.0, false)
	assert_true(car.position.z > 42.0, "fährt wieder: z=%.1f" % car.position.z)
	car.free()


func test_server_takes_plausible_swimmers_only() -> void:
	var p := PlayerRecord.new("gast")
	var msg := {"x": 0.0, "z": 0.0, "yaw": 0.0, "modus": 1, "haltung": 2, "hoehe": -1.5}
	SwimRules.move(p, msg, Vector2(0, 0), 1, 1.0)
	assert_eq(p.posture, AvatarSwim.Posture.SWIM)
	assert_eq(SwimRules.entry_fields(p), {"haltung": 2, "hoehe": -1.5})
	SwimRules.move(p, msg, Vector2(0, 60), 1, 2.0)
	assert_eq(p.posture, AvatarSwim.Posture.DRY, "Schwimmen an Land gilt als Gehen")
	assert_eq(SwimRules.entry_fields(p), {"haltung": 0})
	assert_true(SwimRules.max_speed(1, 2) < AvatarController.RUN_SPEED, "Schwimmer langsamer")
	assert_eq(GameMessage.problem(GameMessage.movement(1, "gast", Vector2.ZERO, 0.0, 1)), "")


func test_client_sends_swim_fields_only_to_a_server_that_takes_them() -> void:
	var state := ClientState.new()
	var report := {"swim": {"haltung": 3, "hoehe": -2.345}}
	var old := MovementExtras.add({}, report, {}, state)
	assert_false(old.has("haltung"), "alter Server: nichts Neues")
	state.swim_net = true
	var msg := MovementExtras.add(
		GameMessage.movement(1, "g", Vector2.ZERO, 0.0, 1), report, {}, state
	)
	assert_eq(msg["haltung"], 3)
	assert_almost_eq(float(msg["hoehe"]), -2.35, 0.001)
	assert_eq(GameMessage.problem(msg), "", "Nachricht gültig")


func test_remote_swimmer_without_server_data_follows_the_water() -> void:
	var r := RemoteSwim.new()
	var y := r.height(Vector3(0, 0, 0), 0.0, null)
	assert_eq(r.shown, AvatarSwim.Posture.SWIM, "alter Server: Wasser entscheidet")
	assert_almost_eq(y, -0.2 - AvatarSwim.FLOAT, 0.01)
	r.report(AvatarSwim.Posture.DIVE, -3.0)
	assert_almost_eq(r.height(Vector3(0, 0, 0), 0.0, null), -3.0, 0.01)
	assert_eq(r.shown, AvatarSwim.Posture.DIVE)


func test_pets_wait_on_the_shore_or_swim_and_never_sink() -> void:
	var cat := PetWater.new()
	var dry := cat.place(Vector2(0, 30), Vector3(0, 0, 30), "katze", 1.0, 0.0)
	assert_eq(dry, Vector3(0, 0, 30))
	var wait := cat.place(Vector2(0, 5), Vector3(0, -1.5, 3), "katze", 1.0, 0.0)
	assert_eq(cat.posture, -1, "Katze wartet")
	assert_eq(wait, Vector3(0, 0, 30), "am letzten trockenen Platz")
	var dog := PetWater.new()
	var swim := dog.place(Vector2(0, 5), Vector3(0, -1.5, 3), "hund", 1.0, 0.0)
	assert_eq(dog.posture, 2, "Hund schwimmt")
	assert_true(swim.y > WaterQuery.at(Vector2(0, 5)).bed, "nie unter dem Grund")
