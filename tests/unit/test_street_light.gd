extends "res://tests/test_case.gd"
## The light of lamps, signs and windows reaches the shaders ([StreetLight]).


func test_grid_holds_every_kind_of_light() -> void:
	if not ClassDB.class_exists(StreetLight.NATIVE):
		return
	var sign := Transform3D(Basis.from_scale(Vector3(4, 1, 3)), Vector3(20, 0, 0))
	var pane := Transform3D(Basis.from_scale(Vector3(2, 1.8, 1)), Vector3(40, 0, 0))
	var signs: Array[Transform3D] = [sign]
	var panes: Array[Transform3D] = [pane]
	var g: Dictionary = ClassDB.class_call_static(
		StreetLight.NATIVE,
		&"grid",
		PackedVector3Array([Vector3.ZERO]),
		PackedColorArray([Color.WHITE]),
		signs,
		PackedColorArray([Color.RED]),
		PackedVector3Array([Vector3(60, 0, 0)]),
		panes,
		PackedFloat32Array([0.6]),
		Color.WHITE
	)
	var grid: Vector4 = g["grid"]
	assert_true(grid.z >= 8.0 and grid.w >= 1.0, "four lights in a row: %s" % grid)
	var data: PackedByteArray = g["data"]
	assert_eq(data.size(), int(g["width"]) * int(g["height"]) * 16)
	var kinds := {}
	for cell: int in int(grid.z * grid.w):
		var from := int(data.decode_float(cell * 16))
		for i: int in int(data.decode_float(cell * 16 + 4)):
			kinds[int(data.decode_float((from + i * 3 + 1) * 16))] = true
	assert_eq(kinds.size(), 3, "lamps, signs and panes")


func test_signs_start_at_their_wall() -> void:
	var owner := Node3D.new()
	var deep := 3.0
	var middle := Vector3(0, CityNeon.POOL_Y, deep * 0.5 - CityNeon.POOL_WALL)
	var pool := Transform3D(Basis.from_scale(Vector3(4, 1, deep)), middle)
	StreetLight.set_signs(owner, [pool], [Color.RED] as Array[Color])
	var feet: Array = StreetLight._signs[owner.get_instance_id()]["feet"]
	assert_true((feet[0] as Transform3D).origin.is_zero_approx(), "at the wall")
	StreetLight._forget(owner.get_instance_id())
	owner.free()


func test_only_the_lowest_quality_keeps_the_patches() -> void:
	var before := Settings.data.graphics.light_quality
	Settings.data.graphics.light_quality = SettingsOptions.Quality.LOW
	StreetLight.follow_settings()
	assert_false(StreetLight.enabled)
	Settings.data.graphics.light_quality = SettingsOptions.Quality.MEDIUM
	Settings.changed.emit(&"graphics")
	assert_true(StreetLight.enabled, "follows while the game runs")
	Settings.data.graphics.light_quality = before
	Settings.changed.disconnect(StreetLight._on_settings)  # else a later test turns it on again
	StreetLight.use(false, Engine.get_main_loop() as SceneTree)


func test_a_material_without_light_has_no_pass() -> void:
	StreetLight.enabled = true
	assert_true(StreetLight.pass_of(StandardMaterial3D.new()) == null)
	StreetLight.enabled = false


func test_snow_lies_on_the_light_and_goes_again() -> void:
	StreetLight.enabled = true
	var mat := StandardMaterial3D.new()
	StreetLight.put_on(mat, Color.WHITE)
	var light := mat.next_pass
	assert_true(light != null, "lit")
	SnowLayer.put_on(mat)
	SnowLayer.show_cover(1.0)
	assert_eq(mat.next_pass, light, "the light stays below the snow")
	assert_true(light.next_pass != null, "snow lies on it")
	SnowLayer.show_cover(0.0)
	assert_eq(mat.next_pass, light, "only the light")
	assert_true(light.next_pass == null, "no snow left")
	StreetLight.enabled = false


func test_no_extra_pass_while_the_light_is_off() -> void:
	StreetLight.enabled = false
	var mat := StandardMaterial3D.new()
	StreetLight.put_on(mat, Color.WHITE)
	assert_true(mat.next_pass == null, "off")
	StreetLight.enabled = true
	StreetLight.hang()
	assert_eq(mat.next_pass, mat.get_meta(StreetLight.PASS), "on")
	StreetLight.enabled = false
	StreetLight.hang()
	assert_true(mat.next_pass == null, "off again")
