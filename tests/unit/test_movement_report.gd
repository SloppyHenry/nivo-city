extends "res://tests/test_case.gd"
## Reporting movement: throttling, mode switch and staged rides via client and server.

const M := PlayerModeSwitch.Mode
const DT := 1.0 / 60.0

var _frame: int = 0
var _host: GameHost
var _client: GameClient
var _rejected: Array[String] = []


func before_each() -> void:
	_frame = 1
	_rejected = []
	var ends := LocalLink.pair(func() -> int: return _frame)
	_host = GameHost.new()
	_host.setup(ends[1])
	_client = GameClient.new()
	_client.setup(ends[0])
	_client.rejected.connect(func(code: String, _t: String) -> void: _rejected.append(code))
	_client._ready()


func after_each() -> void:
	_host.free()
	_client.free()


func _step() -> void:
	_frame += 1
	_host._process(DT)
	_client._process(DT)


## Drives for [param seconds] at [param speed] m/s from [param start]; returns the target.
func _travel(start: Vector2, speed: float, seconds: float, mode: int) -> Vector2:
	var pos := start
	for i: int in int(seconds / DT):
		pos.x += speed * DT
		_client.report_movement(pos, 0.5, mode)
		_step()
	return pos


func test_at_most_ten_reports_per_second() -> void:
	var throttle := MovementThrottle.new()
	var sent := 0
	for i: int in 600:
		throttle.offer(Vector2(i, 0), 0.0, M.FUSS)
		if not throttle.take(DT).is_empty():
			sent += 1
	assert_true(sent <= 101, str(sent))
	assert_true(sent >= 80, str(sent))


func test_latest_report_wins_but_mode_changes_stay() -> void:
	var throttle := MovementThrottle.new()
	throttle.offer(Vector2(1, 0), 0.0, M.AUTO)
	throttle.offer(Vector2(2, 0), 0.0, M.AUTO)
	throttle.offer(Vector2(3, 0), 0.0, M.FUSS)
	throttle.offer(Vector2(4, 0), 0.0, M.AUTO)
	var got: Array[float] = []
	for i: int in 30:
		var report := throttle.take(DT)
		if not report.is_empty():
			got.append((report["pos"] as Vector2).x)
	assert_eq(got, [2.0, 3.0, 4.0] as Array[float])
	for i: int in 20:
		throttle.offer(Vector2(i, 0), 0.0, i % 2)
	var count := 0
	for i: int in 100:
		count += 0 if throttle.take(DT).is_empty() else 1
	assert_eq(count, MovementThrottle.MAX_WAITING)


func test_walking_running_driving_pass() -> void:
	var pos := _travel(Vector2.ZERO, AvatarController.WALK_SPEED, 2.0, M.FUSS)
	pos = _travel(pos, AvatarController.RUN_SPEED, 2.0, M.FUSS)
	pos = _travel(pos + Vector2(5.0, 0.0), CarPhysics.MAX_SPEED, 5.0, M.AUTO)
	pos = _travel(pos + Vector2(0.0, 2.5), -AvatarController.WALK_SPEED, 1.0, M.FUSS)
	assert_eq(_rejected.size(), 0, str(_rejected))


func test_too_fast_is_rejected() -> void:
	_travel(Vector2.ZERO, 60.0, 2.0, M.FUSS)
	assert_true(_rejected.has(ServerCore.ERR_MOVEMENT))


func test_nothing_is_reported_before_welcome() -> void:
	_client.report_movement(Vector2.ZERO, 0.0, M.FUSS)
	_step()
	_step()
	_step()
	_step()
	assert_eq(_rejected.size(), 0, str(_rejected))


func test_return_from_build_mode_is_no_jump() -> void:
	_travel(Vector2.ZERO, 10.0, 1.0, M.AUTO)
	_client.jump_next = true
	_client.report_movement(Vector2(800, 800), 0.0, M.AUTO)
	for i: int in 30:
		_step()
	assert_eq(_rejected.size(), 0, str(_rejected))


## A car that drives against the figure shoves it along, but never faster than it could run: the
## server refused these steps for good.
func test_a_car_pushing_the_figure_causes_no_refusal() -> void:
	var avatar := AvatarController.new()
	var car := [Vector3(-6.0, 0.0, PI * 0.5)]
	avatar.standing = func(_at: Vector2) -> Array[Vector3]: return [car[0]] as Array[Vector3]
	for i: int in 300:
		car[0] += Vector3(10.5 * DT, 0.0, 0.0)
		avatar.step(DT, Vector2.ZERO, false)
		_client.report_movement(Vector2(avatar.position.x, avatar.position.z), 0.0, M.FUSS)
		_step()
	assert_true(avatar.position.length() > 1.0, "pushed: %s" % avatar.position)
	assert_eq(_rejected.size(), 0, "refused steps")
	avatar.free()
