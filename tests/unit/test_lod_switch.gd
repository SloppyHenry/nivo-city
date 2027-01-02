extends "res://tests/test_case.gd"
## Near/far switching: hysteresis without flipping back and forth, always exactly one half visible.


func test_hysteresis_keeps_state_inside_band() -> void:
	var limit := 200.0
	var inside := limit + LodSwitch.HYSTERESIS * 0.5
	assert_eq(LodSwitch.wants_far(inside, limit, false), false, "nah bleibt nah")
	assert_eq(LodSwitch.wants_far(inside, limit, true), true, "fern bleibt fern")
	assert_eq(LodSwitch.wants_far(limit + 100.0, limit, false), true, "weit weg: fern")
	assert_eq(LodSwitch.wants_far(limit - 100.0, limit, true), false, "dicht dran: nah")


func test_exactly_one_half_visible_while_driving_back_and_forth() -> void:
	var lod := LodSwitch.new()
	var near := Node3D.new()
	var far := Node3D.new()
	lod.add(near, Vector3.ZERO, 200.0, false)
	lod.add(far, Vector3.ZERO, 200.0, true)
	var switches := 0
	var before := true
	for x: float in [100.0, 195.0, 205.0, 195.0, 205.0, 230.0, 205.0, 195.0, 170.0]:
		lod.update(Vector3(x, 0.0, 0.0))
		assert_true(near.visible != far.visible, "genau eine bei %.0f m" % x)
		if near.visible != before:
			switches += 1
			before = near.visible
	assert_eq(switches, 2, "einmal fern, einmal zurück")
	near.free()
	far.free()
	lod.free()


func test_new_batch_inside_band_is_visible_at_once() -> void:
	var lod := LodSwitch.new()
	var near := Node3D.new()
	var far := Node3D.new()
	lod.update(Vector3(205.0, 0.0, 0.0))
	lod.add(near, Vector3.ZERO, 200.0, false)
	lod.add(far, Vector3.ZERO, 200.0, true)
	lod.update(Vector3(205.0, 0.0, 0.0))
	assert_true(far.visible and not near.visible, "kein Loch im Band")
	near.free()
	far.free()
	lod.free()


func test_apartment_window_counts_only_for_a_camera_inside() -> void:
	var window := Vector3(-50.0, 15.0, 805.0)
	var inside := Vector3(-50.0, InteriorStreamer.INSTANCE_Y + 2.0, 805.0)
	var street := Vector3(-300.0, 2.6, -434.0)
	var before := LodSwitch.watch_from
	LodSwitch.watch_from = window
	assert_eq(LodSwitch.eye_for(inside), window, "in der Wohnung: Blick aus dem Fenster")
	assert_eq(LodSwitch.eye_for(street), street, "über der Stadt: die Kamera selbst")
	assert_eq(LodSwitch.eye_for(Vector3.INF), window, "ohne Kamera: das Fenster")
	LodSwitch.watch_from = Vector3.INF
	assert_eq(LodSwitch.eye_for(street), street, "ohne Wohnung: die Kamera")
	assert_eq(LodSwitch.eye_for(Vector3.INF), Vector3.INF, "weder noch")
	LodSwitch.watch_from = before


## A house whose near stages are built close to the inner limit shows exactly one stage: built in
## the frame of a jump it used to vanish, built some frames later two stages stood in each other.
func test_a_house_built_near_the_inner_limit_shows_one_stage() -> void:
	for inner: float in [78.0, 120.0]:
		for d: float in [50.0, 64.0, 70.0, 77.0, 79.0, 92.0, 119.0, 121.0, 134.0, 156.0, 180.0]:
			_check_one_stage(inner, d, false)
			_check_one_stage(inner, d, true)


func _check_one_stage(inner: float, d: float, later: bool) -> void:
	var lod := LodSwitch.new()
	var far := Node3D.new()
	var near := Node3D.new()
	var mid := Node3D.new()
	far.set_meta(NearStages.META_ALONE, true)
	lod.add(far, Vector3.ZERO, 140.0, true)
	lod.update(Vector3(400.0, 0.0, 0.0))
	if later:
		lod.update(Vector3(d, 0.0, 0.0))
	lod.add_band(mid, Vector3.ZERO, inner, 140.0)
	lod.add(near, Vector3.ZERO, inner, false)
	lod.joined(far, [near, mid])
	for x: float in [d, d + 4.0, d - 4.0, d]:
		lod.update(Vector3(x, 0.0, 0.0))
		var shown := int(near.visible) + int(mid.visible) + int(far.visible)
		var what := "at %.0f m, inner limit %.0f m, built later: %s" % [x, inner, later]
		assert_eq(shown, 1, what)
	for node: Node in [near, mid, far, lod]:
		node.free()
