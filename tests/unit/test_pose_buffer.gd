extends "res://tests/test_case.gd"
## Other players' figures stay smooth when reports are late, bundled or missing. Fixed time
## stamps, no server: figure 5 m/s, boat 9 and 14 m/s, car 30 m/s.

const DELAY := RemotePlayers.DELAY
const FRAME := 1.0 / 60.0
const SPEEDS: Array[float] = [5.0, 9.0, 14.0, 30.0]


## Way after [param t] seconds: speeds up for 1.5 s, then drives evenly.
static func _way(speed: float, t: float) -> float:
	return speed * (t * t / 3.0 if t < 1.5 else t - 0.75)


## Shows reports sent every 0.1 s that arrive at [param arrivals] (INF = lost); returns
## Vector2(fastest shown speed, how far behind the plain interpolation at the end).
static func _play(speed: float, arrivals: PackedFloat64Array) -> Vector2:
	var buffer := PoseBuffer.new()
	var next := 0
	var last := NAN
	var out := Vector2.ZERO
	for f: int in 270:
		var now := 100.0 + f * FRAME
		while next < arrivals.size() and arrivals[next] <= f * FRAME:
			buffer.add(now, Vector2(0.0, _way(speed, next * 0.1)), 0.0)
			next += 1
		while next < arrivals.size() and is_inf(arrivals[next]):
			next += 1
		var pose := buffer.follow(now - DELAY)
		if pose.is_empty():
			continue
		var z := (pose["pos"] as Vector2).y
		if not is_nan(last):
			var speed_now := (z - last) / FRAME
			out.x = maxf(out.x, speed_now if speed_now > -0.1 else INF)  # never backwards
		last = z
		out.y = (buffer.sample(now - DELAY)["pos"] as Vector2).y - z
	return out


## Arrival times of 45 reports, changed by [param change] (index, time) -> time.
static func _arrivals(change: Callable) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i: int in 45:
		out.append(change.call(i, i * 0.1))
	return out


func _check(name: String, change: Callable) -> void:
	for speed: float in SPEEDS:
		var got := _play(speed, _arrivals(change))
		# After a gap of 0.3 s the last second of reports holds the way of up to 1.4 s.
		var most := speed * 1.4 * PoseBuffer.CATCH_UP + PoseBuffer.CATCH_UP_EXTRA + 0.1
		assert_true(got.x <= most, "%s, %.0f m/s: shown with %.1f" % [name, speed, got.x])
		assert_true(got.y < 0.5, "%s, %.0f m/s: %.2f m behind" % [name, speed, got.y])


func test_even_reports_are_shown_as_they_are() -> void:
	for speed: float in SPEEDS:
		var got := _play(speed, _arrivals(func(_i: int, t: float) -> float: return t))
		assert_true(got.x < speed * 1.25 + 0.1, "%.0f m/s: %.1f" % [speed, got.x])
		assert_almost_eq(got.y, 0.0, 0.01)


func test_a_gap_is_made_up_for_over_several_frames() -> void:
	for gap: float in [0.1, 0.2, 0.3]:
		var late := func(_i: int, t: float) -> float:
			return 2.0 + gap if t > 1.95 and t < 2.0 + gap else t
		_check("gap %.1f s" % gap, late)


func test_late_bundled_and_lost_reports_do_not_jerk() -> void:
	_check("late", func(i: int, t: float) -> float: return t + 0.08 if i % 5 == 0 else t)
	_check("bundled", func(i: int, _t: float) -> float: return (floori(i / 3.0) * 3 + 2) * 0.1)
	_check("lost", func(i: int, t: float) -> float: return INF if i in [18, 19] else t)


func test_turning_catches_up_with_the_way() -> void:
	var buffer := PoseBuffer.new()
	buffer.add(1.0, Vector2.ZERO, 0.0)
	buffer.follow(1.0)
	buffer.add(1.001, Vector2(0.0, 2.0), 1.0)
	var pose := buffer.follow(1.02)
	var part := (pose["pos"] as Vector2).y / 2.0
	assert_true(part > 0.0 and part < 0.5)
	assert_almost_eq(float(pose["yaw"]), part, 0.001)


func test_put_elsewhere_is_there_at_once() -> void:
	for far: float in [8.0, 500.0]:
		var buffer := PoseBuffer.new()
		buffer.add(1.0, Vector2.ZERO, 0.0)
		buffer.follow(1.0)
		buffer.add(1.1, Vector2(far, 0.0), 0.0)
		assert_almost_eq((buffer.follow(1.1)["pos"] as Vector2).x, far, 0.001)


func test_getting_in_shows_the_new_place_at_once() -> void:
	var view := RemotePlayers.new()
	var foot := {"id": "b", "name": "Ben", "x": 0.0, "z": 0.0, "yaw": 0.0, "modus": 1}
	var time := RemotePlayers._now()
	view.show_players([foot])
	view.figure("b").advance(time - DELAY, FRAME)
	var car := foot.duplicate()
	car["x"] = 2.0
	car["modus"] = PlayerModeSwitch.Mode.AUTO
	view.show_players([car])
	view.figure("b").advance(time - DELAY + FRAME, FRAME)
	assert_almost_eq(view.figure("b").position.x, 2.0, 0.001)
	view.free()
