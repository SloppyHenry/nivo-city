extends "res://tests/test_case.gd"
## Display side of crashes: K.O. screen, dents on AI cars, wire flag for guests.


func test_ko_screen_shows_one_big_ko() -> void:
	var img := CitizenKo.image()
	var rows := {}
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).is_equal_approx(NeonPalette.NEON_PINK):
				rows[y] = true
	assert_true(rows.size() >= img.get_height() - 2, "the letters fill the screen height")


func test_body_lies_down_and_gets_up() -> void:
	var body := CitizenBody.new()
	body.setup(CitizenProfileGenerator.generate(RandomNumberGenerator.new()))
	CitizenKo.show_on(body, 1.0, true)
	assert_true(is_equal_approx(body.rotation.x, -PI * 0.5), "flat on the back")
	assert_true(body.find_child(CitizenKo.NODE_NAME, true, false) != null, "screen attached")
	CitizenKo.show_on(body, 0.0, false)
	assert_true(is_zero_approx(body.rotation.x), "upright again")
	body.free()


func test_vehicle_takes_damage_values() -> void:
	var v := Vehicle.new()
	v.show_damage(PackedFloat32Array([0.5, 0, 2, 0.3, 0, 0, 0, 0, 0, 0]), 0)
	assert_true(is_equal_approx(v.damage, 0.5), "damage stored")
	v.free()


func test_knocked_out_flag_is_no_other_pose() -> void:
	var others := [
		TrafficCodec.INSIDE,
		TrafficCodec.SIT,
		TrafficCodec.BEND,
		TrafficCodec.TALK,
		TrafficCodec.EAT,
		TrafficCodec.LOOK
	]
	assert_true(not others.has(TrafficCodec.KNOCKED_OUT), "own code")
	# The looking pose (window, poster, phone) has its own code in the pose bits too.
	var mask := TrafficCodec.POSE_MASK | TrafficCodec.GESTURE
	assert_eq(TrafficCodec.LOOK & mask, TrafficCodec.LOOK, "fits the pose bits")
	assert_eq(others.count(TrafficCodec.LOOK), 1, "LOOK unique")
