extends "res://tests/test_case.gd"
## Same picture for everyone: other players in a car as a car, traffic lights by the server clock.

const M := PlayerModeSwitch.Mode


func _entry(mode: int, x: float = 1.0) -> Dictionary:
	return {"id": "anna", "name": "Anna", "x": x, "z": 2.0, "yaw": 0.5, "modus": mode}


func test_driver_is_shown_as_a_car() -> void:
	var view := RemotePlayers.new()
	view.show_players([_entry(M.AUTO)])
	var figure := view.figure("anna")
	figure.advance(1.0e12, 0.016)
	assert_true(figure.car.visible)
	assert_false(figure.body.visible)
	assert_almost_eq(figure.rotation.y, 0.5)
	assert_true(figure.car.get_node_or_null("Modell") != null, "Blender GLB car, not voxels")
	assert_false(figure.car_model.wheels.is_empty())
	view.show_players([_entry(M.FUSS)])
	figure.advance(1.0e12, 0.016)
	assert_false(figure.car.visible)
	assert_true(figure.body.visible)
	view.free()


func test_walker_gets_no_car() -> void:
	var view := RemotePlayers.new()
	view.show_players([_entry(M.FUSS)])
	view.figure("anna").advance(1.0e12, 0.016)
	assert_eq(view.figure("anna").car, null)
	view.free()


func test_server_time_follows_and_snaps() -> void:
	var time := ServerTime.new()
	time.advance(1.0)
	assert_false(time.known)
	time.sync(100.0)
	time.advance(0.5)
	assert_almost_eq(time.seconds, 100.5)
	time.sync(100.6)
	assert_almost_eq(time.seconds, 100.52)
	time.sync(200.0)
	assert_almost_eq(time.seconds, 200.0)


## After a hitch of 1 s the engine reports only a part of it, and reports of the server waited.
func test_server_time_counts_a_hitch_in_full() -> void:
	var time := ServerTime.new()
	time.tick(0.016, 1_000_000)
	time.sync(100.0)
	time.tick(0.016, 1_016_000)
	assert_almost_eq(time.seconds, 100.016)
	time.tick(0.133, 2_016_000)
	assert_almost_eq(time.seconds, 101.016)
	time.sync(100.3)
	assert_almost_eq(time.seconds, 101.016, 0.0001, "an old report does not pull it back")
	time.tick(0.016, 2_032_000)
	time.sync(100.932)
	assert_true(time.seconds < 101.03, "a fresh one does")
	time.sync(50.0)
	assert_true(time.seconds < 50.1, "far off: jumps")


## Single player: only the frames count, so a pause stops the clock.
func test_server_time_without_real_time_follows_the_frames() -> void:
	var time := ServerTime.new()
	time.tick(0.016)
	time.sync(100.0)
	time.tick(0.133)
	assert_almost_eq(time.seconds, 100.133)


func test_two_players_see_the_same_phase() -> void:
	var timing := TrafficTiming.new()
	var now: Array[float] = [1234.5]
	var early := TrafficLightController.new()
	var late := TrafficLightController.new()
	for lights: TrafficLightController in [early, late]:
		lights.timing = timing
		var layout := TrafficLayout.new()
		layout.intersection_count = 3
		lights.setup_layout(layout)
		lights.clock = func() -> float: return now[0]
	early.tick(7.0)
	early.tick(2.0)
	late.tick(0.1)
	for i: int in 3:
		assert_eq(early.model(i).phase(), late.model(i).phase())
		var expected := fposmod(1234.5 + i * 4.0, timing.cycle_length())
		assert_almost_eq(late.model(i).time, expected, 0.001)
	early.free()
	late.free()


func test_shared_clock_reports_phase_changes() -> void:
	var lights := TrafficLightController.new()
	lights.timing = TrafficTiming.new()
	var layout := TrafficLayout.new()
	layout.intersection_count = 1
	lights.setup_layout(layout)
	var now: Array[float] = [0.0]
	lights.clock = func() -> float: return now[0]
	var changes: Array[int] = []
	lights.phase_changed.connect(func(i: int) -> void: changes.append(i))
	lights.tick(0.0)
	now[0] = lights.timing.green + 0.1
	lights.tick(0.0)
	lights.tick(0.0)
	assert_eq(changes, [0] as Array[int])
	lights.free()
