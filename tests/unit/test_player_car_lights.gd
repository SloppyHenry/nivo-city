extends "res://tests/test_case.gd"
## Regression tests for player car road light cones (headlights, taillights, brake lights).


func test_player_car_has_traffic_beam_and_tail_on_all_graphics_tiers() -> void:
	var prev_q: int = Settings.data.graphics.light_quality
	for q: int in [0, 1, 2, 3]:
		Settings.data.graphics.light_quality = q
		for typ: StringName in [VehicleModels.PLAYER_TYPE, &"car_ev_sedan", &"util_delivery_van"]:
			var car := PlayerCar.new()
			car.setup(Color.RED, [], 100.0, typ)
			assert_true(car.lights != null, "lights attached for %s (q=%d)" % [typ, q])
			var beam := car.lights.get_node_or_null("BeamVolume") as MultiMeshInstance3D
			var tail := car.lights.get_node_or_null("TailBeam") as MultiMeshInstance3D
			assert_true(beam != null and tail != null, "beam and tail exist")
			assert_eq(beam.multimesh.instance_count, 1, "one headlight beam volume")
			assert_eq(tail.multimesh.instance_count, 1, "one tail light spot")
			assert_true(beam.multimesh.use_colors and beam.multimesh.use_custom_data, "beam flags")
			assert_true(tail.multimesh.use_colors and tail.multimesh.use_custom_data, "tail flags")
			var b_mat := beam.material_override as ShaderMaterial
			var t_mat := tail.material_override as ShaderMaterial
			assert_eq(b_mat.shader, VehicleBeamVolumes.SHADER, "beam shader matches traffic")
			assert_eq(t_mat.shader, VehicleLights.BEAM_SHADER, "tail shader matches traffic")
			assert_eq(
				car.lights.headlight_color,
				NeonPalette.HEADLIGHT,
				"default headlight color matches traffic"
			)
			assert_almost_eq(
				car.lights.beam_custom.r,
				VehicleBeamVolumes.ENERGY,
				1e-4,
				"beam energy matches traffic"
			)
			assert_almost_eq(
				car.lights.beam_custom.b,
				VehicleBeamVolumes.OPACITY,
				1e-4,
				"beam opacity matches traffic"
			)
			assert_almost_eq(
				car.lights.tail_custom.r,
				VehicleLights.PLAIN_ENERGY,
				1e-4,
				"tail energy matches traffic"
			)
			car.free()
	Settings.data.graphics.light_quality = prev_q


func test_player_car_brake_light_and_park_toggle_ground_lights() -> void:
	var car := PlayerCar.new()
	car.setup(Color.RED, [], 100.0, VehicleModels.PLAYER_TYPE)
	car.drive(0.05, 1.0, 0.0, false)
	assert_almost_eq(
		car.lights.tail_custom.r,
		VehicleLights.PLAIN_ENERGY,
		1e-4,
		"plain rear energy while driving"
	)
	car.drive(0.05, 0.0, 0.0, true)
	assert_almost_eq(
		car.lights.tail_custom.r,
		VehicleLights.BRAKE_FACTOR,
		1e-4,
		"brighter rear energy while braking"
	)
	car.park()
	assert_false(car.lights.visible, "ground lights off when parked")
	car.unpark()
	assert_true(car.lights.visible, "ground lights on when unparked")
	car.apply_plan({"licht": "#44ccff"})
	assert_eq(car.lights.headlight_color, Color("#44ccff"), "tuned headlight color")
	car.free()
