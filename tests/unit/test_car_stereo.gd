extends "res://tests/test_case.gd"
## The stereo of a tuned car: what others get from the server and what this PC plays.

const ANNA := "anna"
const BEN := "ben"
const STEREO := {"kofferraum": "nc_koffer_anlage_2"}

var _now: int = 1_800_000_000


## Anna drives her own car with a stereo, Ben stands outside.
func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return _now
	for id: String in [ANNA, BEN]:
		core.handle(GameMessage.hello(1, id))
		core.record(id).has_position = true
	var anna := core.record(ANNA)
	anna.car = TuningRules.sanitize(STEREO)
	anna.mode = PlayerModeSwitch.Mode.AUTO
	core.tick(1.0)
	return core


func _loud(core: ServerCore, on: bool) -> Dictionary:
	core.handle(MusicMessage.change(5, ANNA, {"aktion": "laut", "an": on}))
	for msg: Dictionary in core.tick(1.0):
		if msg["typ"] == GameMessage.PROFIL and msg["spieler_id"] == BEN:
			assert_eq(GameMessage.problem(msg), "", "fit for the link")
			var back := GameMessage.decode(GameMessage.encode(msg))
			assert_eq(
				back.get("auto_musik", {}).get("stufe"), msg.get("auto_musik", {}).get("stufe")
			)
			return msg.get("auto_musik", {})
	return {"nichts": true}


func test_others_hear_it_only_while_turned_up() -> void:
	if not MusicRules.available():
		return
	var core := _core()
	var heard := _loud(core, true)
	assert_eq(int(heard.get("stufe", 0)), 2)
	assert_eq(str(heard["titel"]), str(core.record(ANNA).musik["titel"]))
	assert_true(JSON.stringify(heard).length() < 160, "small")
	assert_eq(GameMessage.problem(GameMessage.profile(BEN, ANNA, "Anna", {})), "")
	assert_eq(_loud(core, false), {}, "turned down")
	_loud(core, true)
	var anna := core.record(ANNA)
	anna.mode = PlayerModeSwitch.Mode.FUSS
	MusicDesk.moved(core, anna)
	assert_eq(anna.car_music, {}, "silent once she gets out")
	anna.mode = PlayerModeSwitch.Mode.AUTO
	anna.taken_car = {"typ": "car_minivan", "farbe": "22c7e8"}
	MusicDesk.moved(core, anna)
	assert_eq(anna.car_music, {}, "not in a car from the traffic")


func test_without_a_stereo_nothing_goes_out() -> void:
	if not MusicRules.available():
		return
	var core := _core()
	core.record(ANNA).car = TuningRules.sanitize({"kofferraum": "nc_koffer_led"})
	_loud(core, true)
	assert_eq(core.record(ANNA).car_music, {})
	core.record(ANNA).car = TuningRules.sanitize({"kofferraum": "nc_koffer_sound"})
	_loud(core, false)
	assert_eq(int(_loud(core, true).get("stufe", 0)), 1, "the older one still works")


func test_indoors_the_street_is_told() -> void:
	var anna := PlayerRecord.new(ANNA)
	var ben := PlayerRecord.new(BEN)
	ben.place = {"gebaeude": "laeden/kiosk@10,20", "stock": 0}
	anna.position = Vector2(20.0, 0.0)
	var both: Array[PlayerRecord] = [anna, ben]
	var cast := StereoBroadcast.new()
	assert_eq(cast.tick(1.0, both).size(), 0, "no loud car, no message")
	anna.car_music = {"titel": "x", "stufe": 1}
	var out := cast.tick(1.0, both)
	assert_eq(out.size(), 1)
	assert_eq(out[0]["liste"], [{"id": ANNA, "x": 20.0, "z": 0.0}])
	assert_eq(GameMessage.problem(out[0]), "")
	assert_eq(cast.tick(1.0, both).size(), 0, "only on a change")
	anna.position = Vector2(200.0, 0.0)
	assert_eq(cast.tick(1.0, both)[0]["liste"], [], "gone")


func test_only_the_three_nearest_sound() -> void:
	var stereo := CarStereo.new()
	stereo.others = RemotePlayers.new()
	var list: Array = []
	for i: int in 5:
		stereo.set_music("p%d" % i, {"titel": "t", "stufe": 3})
		list.append({"id": "p%d" % i, "x": 40.0 - i * 8.0, "z": 0.0})
	stereo.set_music("klein", {"titel": "t", "stufe": 1})
	list.append({"id": "klein", "x": 0.0, "z": 18.0})
	stereo.set_street(list)
	var near := stereo.nearest(Vector3(0.0, 1.0, 0.0))
	assert_eq(near, ["p4", "p3", "p2"] as Array[String], "the small one reaches 15 m only")
	stereo.others.free()
	stereo.free()


func test_houses_stand_in_between() -> void:
	var lot := Rect2(10.0, -5.0, 10.0, 10.0)
	assert_true(CarStereo.crosses(lot, Vector2(0, 0), Vector2(30, 0)))
	assert_true(CarStereo.crosses(lot, Vector2(0, -20), Vector2(30, 18)), "across")
	assert_false(CarStereo.crosses(lot, Vector2(0, 8), Vector2(30, 8)), "past it")
	assert_false(CarStereo.crosses(lot, Vector2(0, 0), Vector2(9, 0)), "in front")


## The cones follow the beat and rest again; only stereos have any.
func test_cones_move_on_the_beat() -> void:
	var car := Node3D.new()
	var model := PlayerCarModel.new()
	model.build(car, NeonPalette.NEON_PINK)
	model.show_plan(STEREO)
	var cone := model.scene.find_child("Tuning_nc_koffer_anlage_2__bass_1", true, false) as Node3D
	assert_true(cone != null, "cone mounted")
	var rest := cone.position
	model.look.pulse(1.0)
	var way := cone.position.distance_to(rest)
	assert_true(way > 0.001 and way < 0.02, "a few millimetres")
	model.look.pulse(0.0)
	assert_true(cone.position.is_equal_approx(rest))
	model.show_plan({})
	model.look.pulse(1.0)
	car.free()


func test_stereos_are_offered_only_where_they_fit() -> void:
	if not TuningRules.available():
		return
	var offered := func(typ: StringName) -> int:
		var ids := CarParts.parts_for(typ, ["kofferraum"] as Array[String])
		return ids.filter(func(id: String) -> bool: return id.contains("anlage")).size()
	assert_eq(offered.call(&"car_offroad_4x4"), 1)
	assert_eq(offered.call(&"car_jdm_coupe"), 2)
	assert_eq(offered.call(&"car_minivan"), 3)
