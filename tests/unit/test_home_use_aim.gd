extends "res://tests/test_case.gd"
## Which piece of furniture is meant ([HomeUseAim]): distance to the turned footprint, the
## piece in front of the figure wins.


static func _piece(at: Vector3, rot_quarters: int) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = rot_quarters * PI * 0.5
	return n


func test_long_sofa_reachable_along_its_length() -> void:
	var sofa := _piece(Vector3.ZERO, 0)
	var size := Vector2(2.2, 0.85)
	# 1 m beside the centre, 0.3 m in front of the seat edge: close, though 1 m from the centre.
	assert_almost_eq(HomeUseAim.edge_distance(Vector3(1.0, 0, 0.725), sofa, size), 0.3, 1e-4)
	var turned := _piece(Vector3.ZERO, 1)
	assert_almost_eq(HomeUseAim.edge_distance(Vector3(0.725, 0, 1.0), turned, size), 0.3, 1e-4)
	sofa.free()
	turned.free()


func test_piece_in_front_wins_over_the_one_at_the_elbow() -> void:
	var size := Vector2(0.65, 0.62)
	var ahead := _piece(Vector3(0, 0, 0.9), 0)
	var side := _piece(Vector3(0.85, 0, 0), 0)
	var at := Vector3.ZERO
	var facing_z := 0.0
	var a := HomeUseAim.score(at, facing_z, ahead, size)
	var s := HomeUseAim.score(at, facing_z, side, size)
	assert_true(a < s, "in front %.2f beats beside %.2f" % [a, s])
	assert_true(
		HomeUseAim.score(at, PI * 0.5, side, size) < HomeUseAim.score(at, PI * 0.5, ahead, size),
		"turning to it picks the other"
	)
	ahead.free()
	side.free()


func test_seats_have_their_height_and_standing_up_is_in_front() -> void:
	assert_almost_eq(HomeUseLook.seat_height("stuhl_schrott"), 0.47, 1e-4)
	assert_almost_eq(HomeUseLook.seat_height("barhocker_helix_neon"), 0.74, 1e-4)
	assert_almost_eq(HomeUseLook.seat_height("sofa_3sitzer_grau"), 0.43, 1e-4)
	var chair := _piece(Vector3(1, 0, 1), 2)
	chair.set_meta("piece", {"teil": "stuhl_holz"})
	var up := HomeUseLook.stand_point(chair)
	# Turned half round, its front (-z) points to +z: standing up lands at z > 1.
	assert_true(up.z > 1.4 and absf(up.x - 1.0) < 1e-3, "in front of the chair: %s" % up)
	var yaw := HomeUseLook.seat_yaw(chair)
	assert_almost_eq(cos(yaw), 1.0, 1e-3, "seated figure faces out of the front")
	chair.free()
