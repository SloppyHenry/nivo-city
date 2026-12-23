extends "res://tests/test_case.gd"
## The boats as the client shows them ([BoatFleet]): places from the server's list, who may board,
## solid hulls for figures, and the driver of another player at the helm.

var _fleet: BoatFleet
var _others: RemotePlayers


func before_each() -> void:
	WaterQuery.use_city(
		{"rivers": [{"width": 40, "points": [[-500, 0, 0], [500, 0, 0]]}], "lakes": []}, 8.0
	)
	_others = RemotePlayers.new()
	_fleet = BoatFleet.new()
	_fleet.own_id = "ich"
	_fleet.setup(null, _others)


func after_each() -> void:
	_fleet.free()
	_others.free()
	WaterQuery.reset()


func _entry(nr: int, x: float, driver := "") -> Dictionary:
	return {"nr": nr, "x": x, "z": 0.0, "yaw": PI / 2, "fahrer": driver}


func test_list_places_boats_on_the_water() -> void:
	_fleet.show_list([_entry(0, 0.0), _entry(1, 30.0), "Unsinn"])
	assert_eq(_fleet.boats.size(), 2)
	var boat := _fleet.boats[1]
	assert_almost_eq(boat.position.x, 30.0, 0.01)
	var level := WaterQuery.at(Vector2(30, 0)).level
	assert_almost_eq(boat.position.y, level - BoatPhysics.HULL.z, 0.15, "Kiel im Wasser")
	assert_eq(boat.get_meta(&"wave_hull"), BoatPhysics.HULL)
	_fleet.show_list([_entry(0, 0.0)])
	assert_eq(_fleet.boats.size(), 1)


func test_only_free_boats_in_reach() -> void:
	_fleet.show_list([_entry(0, 0.0, "ben"), _entry(1, 30.0)])
	assert_true(_fleet.free_near(Vector2(0, 2), 0.0) == null, "besetzt")
	assert_true(_fleet.free_near(Vector2(30, 3), 0.0) == _fleet.boats[1], "frei")
	assert_true(_fleet.free_near(Vector2(30, 9), 0.0) == null, "zu weit")
	assert_true(_fleet.free_near(Vector2(30, 0), 8.0) == null, "von der Brücke herab")


func test_hull_is_solid_only_at_water_height() -> void:
	_fleet.show_list([_entry(0, 0.0)])
	assert_eq(_fleet.boxes(Vector2(0, 2), 0.0).size(), 2)
	assert_eq(_fleet.boxes(Vector2(0, 2), 8.0).size(), 0, "auf der Brücke darüber")


func test_own_boat_ignores_the_list_while_driving() -> void:
	_fleet.show_list([_entry(0, 0.0, "ich")])
	assert_true(_fleet.mine() == _fleet.boats[0])
	_fleet.own = 0
	_fleet.boats[0].place(Vector2(12, 0), PI / 2)
	_fleet.show_list([_entry(0, 0.0, "ich")])
	assert_almost_eq(_fleet.boats[0].position.x, 12.0, 0.01)


func test_other_driver_sits_at_the_helm() -> void:
	_fleet.show_list([_entry(0, 0.0, "ben")])
	var who := {"id": "ben", "name": "Ben", "x": 5.0, "z": 0.0, "yaw": PI / 2}
	who["modus"] = PlayerModeSwitch.Mode.BOOT
	_others.show_players([who])
	var ben := _others.figure("ben")
	ben.advance(Time.get_ticks_usec() / 1.0e6, 0.1)
	_fleet._process(0.1)
	assert_almost_eq(_fleet.boats[0].position.x, 5.0, 0.05, "Boot ist beim Fahrer")
	var seat := _fleet.boats[0].transform * BoatNode.HELM
	assert_true(ben.position.is_equal_approx(seat), "sitzt am Steuer")
	assert_true(ben.body.visible and ben.body.motion.is_sitting(), "sichtbar, im Sitzen")
