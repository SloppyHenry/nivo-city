extends "res://tests/test_case.gd"
## Light of the cars on everything around them ([CarLight]).


func test_a_row_arrives_in_the_texture() -> void:
	var source := CarLightSource.new()
	source.braking = true
	source.signs = CarLightSource.signs_of(TrafficCodec.HAZARD)
	assert_eq(source.signs, CarLightSource.LEFT | CarLightSource.RIGHT)
	var row := CarLightSource.pack(
		Transform3D.IDENTITY, source.lamps, 2.0, Color.WHITE, true, source.signs
	)
	assert_eq(row.size(), ClassDB.class_get_integer_constant(CarLight.NATIVE, &"ROW"))
	var data: PackedByteArray = ClassDB.class_call_static(
		CarLight.NATIVE,
		&"pack",
		row,
		Vector3.ZERO,
		PackedColorArray([Color.RED]),
		PackedVector3Array(),
		0.0
	)
	var wide := ClassDB.class_get_integer_constant(CarLight.NATIVE, &"WIDTH")
	var high := ClassDB.class_get_integer_constant(CarLight.NATIVE, &"HEIGHT")
	assert_eq(data.size(), wide * high * 16)
	assert_eq(int(data.decode_float(12)), 1, "one car")
	source.free()


func test_patches_show_only_while_it_is_off() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	CarLight.use(false, tree)
	var patch := Node3D.new()
	CarLight.replaces(patch)
	assert_true(patch.visible, "off")
	CarLight.use(true, tree)
	CarLight.replaces(patch)
	assert_false(patch.visible, "built while it is on")
	var mat := StandardMaterial3D.new()
	StreetLight.put_on(mat, Color.WHITE)
	assert_true(mat.next_pass != null, "curbs take the light of the cars too")
	CarLight.use(false, tree)
	CarLight.replaces(patch)
	assert_true(patch.visible and mat.next_pass == null)
	patch.free()


func test_out_of_the_water_only_the_new_light_returns() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var car := PlayerCar.new()
	car.setup(Color.RED, [], 100.0, VehicleModels.PLAYER_TYPE)
	var spot := car.get_node("Scheinwerfer") as SpotLight3D
	CarLight.use(true, tree)
	CarPlunge.light(car, false)
	assert_false(car.lights.visible, "sunk")
	CarPlunge.light(car, true)
	assert_true(car.lights.visible and not spot.visible, "only the shaders light")
	CarLight.use(false, tree)
	CarPlunge.light(car, true)
	assert_true(spot.visible, "the old light")
	car.free()


func test_only_the_lowest_quality_goes_without() -> void:
	var before := Settings.data.graphics.light_quality
	Settings.data.graphics.light_quality = SettingsOptions.Quality.LOW
	CarLight.follow_settings()
	assert_false(CarLight.enabled)
	for quality: int in [SettingsOptions.Quality.MEDIUM, SettingsOptions.Quality.ULTRA]:
		Settings.data.graphics.light_quality = quality as SettingsOptions.Quality
		Settings.changed.emit(&"graphics")
		assert_true(CarLight.enabled, "follows while the game runs")
		assert_true(RoadRelief.wanted(quality as SettingsOptions.Quality))
	assert_false(RoadRelief.wanted(SettingsOptions.Quality.LOW))
	Settings.data.graphics.light_quality = before
	Settings.changed.disconnect(CarLight._on_settings)  # else a later test turns it on again
	CarLight.use(false, Engine.get_main_loop() as SceneTree)


func test_a_car_without_light_is_dark() -> void:
	var car := PlayerCar.new()
	car.setup(Color.RED, [], 100.0, VehicleModels.PLAYER_TYPE)
	car.lights.set_braking(false, -1.0)
	assert_eq(car.lights.source.signs, CarLightSource.LEFT)
	car.lights.set_braking(true, -1.0)
	assert_true(car.lights.source.braking)
	assert_true(car.lights.is_ancestor_of(car.lights.source), "parked = dark")
	car.free()
