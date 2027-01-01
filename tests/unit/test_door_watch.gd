extends "res://tests/test_case.gd"
## Resting doors ([DoorWatch]) and hidden snow caps ([SnowCapSwitch]).

const KEY := "haeuser/stadthaus_laden"


func test_doors_rest_until_the_figure_comes() -> void:
	var city := Node3D.new()
	var doors := EntranceDoors.new()
	city.add_child(doors)
	doors.add_for(KEY, [Transform3D.IDENTITY])
	var watch := DoorWatch.of(city)
	doors.watched_by(watch)
	assert_eq(DoorWatch.of(city), watch)
	assert_false(doors.is_processing(), "Tür arbeitet ohne Figur")
	var at: Vector3 = doors._leaves[0]["center"]
	watch.update(at + Vector3(200.0, 0.0, 0.0))
	assert_false(doors.is_processing())
	watch.update(at + Vector3(EntranceDoors.RADIUS_M + 0.5, 0.0, 0.0))
	assert_true(doors.is_processing(), "Tür schläft, obwohl die Figur kommt")
	RevolvingDoors.focus = at
	OpenRooms.put(Vector3.ZERO)
	doors._process(0.1)
	OpenRooms.drop(Vector3.ZERO)
	watch.update(Vector3(INF, INF, INF))
	assert_true(doors.is_processing(), "Offene Tür bleibt stehen")
	RevolvingDoors.focus = Vector3(INF, INF, INF)
	for i: int in 20:
		doors._process(0.1)
	watch.update(RevolvingDoors.focus)
	assert_false(doors.is_processing(), "Geschlossene Tür arbeitet weiter")
	city.free()


func test_revolving_door_runs_out_before_it_rests() -> void:
	var city := Node3D.new()
	var doors := RevolvingDoors.new()
	city.add_child(doors)
	doors.add_for("wolkenkratzer/wk_nadel", [Transform3D.IDENTITY])
	var watch := DoorWatch.of(city)
	doors.watched_by(watch)
	assert_false(doors.is_processing())
	var turn: DoorTurn = doors._doors[0]["state"]
	RevolvingDoors.focus = (doors._doors[0]["base"] as Transform3D).origin
	watch.update(RevolvingDoors.focus)
	assert_true(doors.is_processing())
	doors._process(0.1)
	assert_true(turn.angle > 0.0)
	RevolvingDoors.focus = Vector3(INF, INF, INF)
	watch.update(RevolvingDoors.focus)
	assert_true(doors.is_processing(), "Drehtür hält mitten in der Drehung an")
	turn._until = -INF
	for i: int in 40:
		doors._process(0.1)
	watch.update(RevolvingDoors.focus)
	assert_false(doors.is_processing())
	city.free()


func test_caps_follow_the_snow_cover() -> void:
	var cap := SnowCarCap.new()
	SnowCapSwitch.shown = true
	SnowCapSwitch.add(cap)
	assert_true(cap.visible and cap.is_processing())
	var caps := SnowCapSwitch.new()
	_settle(caps, cap, 0.0)
	assert_false(cap.visible or cap.is_processing(), "Kappe ohne Schnee sichtbar")
	_settle(caps, cap, 0.022)
	assert_false(cap.visible, "Schalter flattert")
	_settle(caps, cap, 0.03)
	assert_true(cap.visible and cap.is_processing(), "Kappe fehlt im Schnee")
	SnowCapSwitch.shown = true
	cap.free()


func _settle(caps: SnowCapSwitch, cap: Node, cover: float) -> void:
	caps.update(cover, func() -> Array: return [cap])
	while not caps._todo.is_empty():
		caps.update(cover, func() -> Array: return [cap])
