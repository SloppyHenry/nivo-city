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


## A deep map river (level 3 m) along the city river of [method before_each].
func _river_field() -> HeightField:
	var f := HeightField.create(Rect2(-512, -128, 1024, 256))
	f.heights.fill(4.0)
	var r := PackedFloat32Array()
	for x: int in [-500, 0, 500]:
		r.append_array(PackedFloat32Array([x, 0.0, 20.0, 4.0, 3.0]))
	f.waters.add_river(r)
	return f


## Depth of the keel [param z] m ahead of the middle below the drawn water.
func _under(boat: BoatNode, drawn: float, z: float) -> float:
	return drawn - (boat.transform * Vector3(0, 0, z)).y


## The hull lies as deep as it should in the water as drawn: city water at its level, map water
## [constant TerrainMesh.SINK] lower. At full speed the bow comes out, the stern stays in.
func test_draught_against_the_drawn_water() -> void:
	for map_water: bool in [false, true]:
		var what := "Kartenwasser" if map_water else "Stadtwasser"
		if map_water:
			# The city water stays loaded on editor maps, elsewhere.
			var city := [{"width": 40, "points": [[-500, 900, 0], [500, 900, 0]]}]
			WaterQuery.use_city({"rivers": city, "lakes": []}, 8.0)
			WaterQuery.use_field(_river_field())
		var boat := BoatNode.new()
		boat.setup(0, null)
		boat.place(Vector2(-300, 0), PI / 2)
		var level := WaterQuery.at(Vector2(-300, 0)).level
		var drawn := level - (TerrainMesh.SINK if map_water else 0.0)
		assert_almost_eq(_under(boat, drawn, 0.0), 0.45, 0.03, what + ", stehend")
		var least := INF
		for i: int in 900:
			boat.drive(1.0 / 60.0, 1.0, 0.0, false, PackedVector3Array())
			boat.show_pose(1.0 / 60.0)
			least = minf(least, _under(boat, drawn, -3.2))
		assert_true(boat.physics.ahead > 15.0, what + ", schnell: %.1f" % boat.physics.ahead)
		assert_true(least >= 0.2, what + ", Heck in Fahrt: %.2f m" % least)
		assert_true(_under(boat, drawn, 3.2) < least, what + ", Bug höher als das Heck")
		assert_almost_eq(boat.level, level, 0.001, "Pegel für Regeln und Wellen bleibt")
		boat.free()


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
