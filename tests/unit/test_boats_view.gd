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
	var seat := _fleet.boats[0].transform * _fleet.boats[0].helm(ben.body)
	assert_true(ben.position.is_equal_approx(seat), "sitzt am Steuer")
	assert_true(ben.body.visible and ben.body.motion.is_sitting(), "sichtbar, im Sitzen")


## Keel at the waterline's draught and the driver on the seat, whatever origin the model has.
func test_model_decides_keel_and_seat() -> void:
	_fleet.show_list([_entry(0, 0.0)])
	var boat := _fleet.boats[0]
	var scene: Node3D = (boat.get("_model") as PlayerCarModel).scene
	var hull := scene.find_child(String(BoatNode.TYPE), true, false) as MeshInstance3D
	assert_true(hull != null, "Rumpf gefunden")
	var bottom := func() -> float:
		return scene.position.y + (hull.transform * hull.get_aabb()).position.y
	assert_almost_eq(bottom.call(), 0.0, 0.01, "Kiel am Ursprung")
	var anchor := scene.find_child(BoatNode.SEAT_ANCHOR, true, false) as Node3D
	assert_true(anchor != null, "Modell hat den Sitzanker")
	var cushion := scene.transform * anchor.position
	assert_true(boat.seat.is_equal_approx(cushion), "Sitz am Anker: %s" % boat.seat)
	assert_almost_eq(boat.seat.x, BoatNode.SEAT.x, 0.1, "links wie im alten Modell")
	hull.position.y -= 0.48
	boat.call("_fit_model")
	assert_almost_eq(bottom.call(), 0.0, 0.01, "Kiel, wenn der Ursprung höher liegt")
	assert_almost_eq(boat.seat.y, cushion.y, 0.01, "Sitz bleibt am Rumpf")


## A parked car beside the berth: E takes whatever is closer to the figure on foot.
func test_nearer_vehicle_is_offered() -> void:
	_fleet.show_list([_entry(0, 0.0)])
	var city := CityLife.new()
	city.vehicles = VehicleTraffic.new()
	var drive := DriveController.new()
	drive.parked = PlayerCar.new()
	drive.parked.physics.place(Vector2(0, 6), PI / 2)
	drive.parked.position = Vector3(0, 0, 6)
	var modes := PlayerModeSwitch.new()
	modes.set("_city", city)
	modes.set("_drive", drive)
	modes.avatar = AvatarController.new()
	modes.avatar.setup([] as Array[Rect2])
	modes.avatar.ground = func(_x: float, _z: float, _near: float) -> float: return 0.0
	var helm := BoatController.new()
	helm.modes = modes
	helm.fleet = _fleet
	modes.boat_near = helm.distance
	# Hull edge at z = 1.25, car edge at z = 5.05.
	modes.avatar.place(Vector2(0, 2.8), 0.0)
	assert_true(helm.can_board(), "näher am Boot: Boot")
	assert_false(modes.can_enter(), "Auto wird nicht angeboten")
	modes.avatar.place(Vector2(0, 3.6), 0.0)
	assert_true(modes.can_enter(), "näher am Auto: Auto")
	assert_false(helm.can_board(), "Boot wird nicht angeboten")
	modes.avatar.place(Vector2(0, 2.8), 0.0)
	helm.taxi_near = func(_at: Vector2) -> float: return 0.5
	assert_false(helm.can_board(), "ein Taxi ist noch näher")
	helm.taxi_near = Callable()
	drive.parked.free()
	drive.parked = null
	assert_true(helm.can_board(), "ohne Auto das Boot")
	helm.view.camera.free()
	helm.get("_horn").free()
	for n: Node in [helm, modes.avatar, modes, drive, city.vehicles, city]:
		n.free()
