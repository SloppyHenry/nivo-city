extends Node
## Sequence for [code]parken_spiel.gd[/code]: real figure, real keys.

const SHOTS_DIR := "user://parken_spiel/"

var _fails := 0
var _modes: PlayerModeSwitch
var _client: GameClient
var _drive: DriveController
var _own: OwnCar


func start() -> void:
	if not await _boot():
		print("PARKEN ERGEBNIS FEHLER: Welt nicht bereit")
		return
	await _wait(3.0)
	var spot := OwnCarRules.parked_spot(_client.state.life)
	_check(not spot.is_empty(), "eigenes Auto steht laut Server: %s" % spot)
	_check(_drive.own != null, "eigenes Auto steht in der Welt")
	var parked := _own.city.poses.size()
	_check(parked > 50, "parkende Autos in der Stadt: %d" % parked)
	_check(_own.city.get_child_count() > 10, "Zellen gebaut: %d" % _own.city.get_child_count())
	await _locked_check()
	await _own_car_round()
	_end()


## Walks to a parked city car: the prompt says locked, E does nothing.
func _locked_check() -> void:
	var tried: Array[Vector3] = []
	var code := PlayerModeSwitch.NO_CAR
	var best := Vector3.INF
	for attempt: int in 3:
		best = _quiet_parked_car(tried)
		tried.append(best)
		var side := Vector2(cos(best.z), -sin(best.z)) * 2.4
		await _go(Vector2(best.x, best.y) + side, 40.0)
		for i: int in 10:
			await _wait(0.5)
			code = _modes.near_car()
			if code == PlayerModeSwitch.LOCKED_CAR:
				break
		print("  Stadtauto bei %s, Code %d" % [Vector2(best.x, best.y).snapped(Vector2.ONE), code])
		if code == PlayerModeSwitch.LOCKED_CAR:
			break
	_check(code == PlayerModeSwitch.LOCKED_CAR, "fremdes geparktes Auto ist abgeschlossen")
	_aim_at(Vector2(best.x, best.y))
	await _shot("1_abgeschlossen")
	_key(KEY_E)
	await _wait(0.5)
	_check(_modes.mode == PlayerModeSwitch.Mode.FUSS, "E steigt nicht ein")


## The parked city car nearest the player on a quiet side street (no traffic within 25 m).
func _quiet_parked_car(skip: Array[Vector3]) -> Vector3:
	var me := _modes.spot()
	var traffic := get_tree().current_scene.find_child("CityLife", true, false) as CityLife
	var best := Vector3.INF
	for p: Vector3 in _own.city.poses:
		var at := Vector2(p.x, p.y)
		if p in skip or at.distance_to(me) >= Vector2(best.x, best.y).distance_to(me):
			continue
		var busy := false
		for v: Vehicle in traffic.vehicles.vehicles:
			busy = busy or Vector2(v.position.x, v.position.z).distance_to(at) < 25.0
		if not busy:
			best = p
	return best


## Walks to the own car, gets in, drives a bit, gets out: it stays and the server knows where.
func _own_car_round() -> void:
	var car := Vector2(_drive.own.position.x, _drive.own.position.z)
	var side := Vector2(cos(_drive.own.physics.yaw), -sin(_drive.own.physics.yaw)) * 2.5
	await _go(car - side, 60.0)
	if _modes.spot().distance_to(car - side) > 3.0:
		# A straight walk can run into a house; then the figure is put there.
		print("  Weg blockiert, Figur wird neben das Auto gesetzt")
		_modes.put(car - side, 0.0, PlayerModeSwitch.Mode.FUSS)
		await _wait(1.0)
	await _wait(0.6)
	_aim_at(car)
	await _shot("2_eigenes_auto_blinkt")
	_check(_modes.can_enter(), "am eigenen Auto: Einsteigen möglich")
	_key(KEY_E)
	await _wait(1.0)
	_check(_modes.mode == PlayerModeSwitch.Mode.AUTO and _drive.driving_own, "eigenes Auto fährt")
	Input.action_press("car_forward")
	await _wait(2.5)
	Input.action_release("car_forward")
	Input.action_press("car_back")
	await _wait(1.5)
	Input.action_release("car_back")
	await _wait(2.0)
	var at := Vector2(_drive.car.position.x, _drive.car.position.z)
	var yaw := _drive.car.physics.yaw
	_key(KEY_E)
	await _wait(2.0)
	_check(_drive.own != null and _drive.car == null, "ausgestiegen, Auto bleibt stehen")
	var spot := OwnCarRules.parked_spot(_client.state.life)
	var server := Vector2(float(spot.get("x", 0)), float(spot.get("z", 0)))
	_check(
		server.distance_to(at) < 2.0,
		"Server kennt den Abstellort (%.1f m)" % server.distance_to(at)
	)
	_check(absf(float(spot.get("yaw", 99)) - yaw) < 0.05, "Server kennt die Richtung")
	print("  Auto von %s nach %s gefahren" % [car.snapped(Vector2.ONE), at.snapped(Vector2.ONE)])
	_aim_at(at)
	await _shot("3_ausgestiegen")


func _end() -> void:
	print("PARKEN ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _boot() -> bool:
	var t_end := Time.get_ticks_msec() + 240000
	var i := 0
	while Time.get_ticks_msec() < t_end:
		i += 1
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
		_client = w.get_node_or_null("GameClient") as GameClient
		_drive = w.get_node_or_null("DriveController") as DriveController
		_own = w.get_node_or_null("OwnCar") as OwnCar
		if _modes != null and _modes.avatar == null and _client != null and _client.state.welcomed:
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
		if _modes != null and _modes.avatar != null and _own != null and _client.state.welcomed:
			return true
	return false


func _aim_at(target: Vector2) -> void:
	if _modes.avatar == null:
		return
	var d := target - _modes.spot()
	_modes.avatar.camera.yaw = atan2(d.x, d.y)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _go(goal: Vector2, max_s: float) -> void:
	var t_end := Time.get_ticks_msec() + int(max_s * 1000.0)
	var av := _modes.avatar
	while Time.get_ticks_msec() < t_end:
		var d := goal - _modes.spot()
		if d.length() < 1.0:
			break
		av.camera.yaw = atan2(d.x, d.y)
		Input.action_press("move_forward")
		if d.length() > 6.0:
			Input.action_press("avatar_run")
		else:
			Input.action_release("avatar_run")
		await get_tree().physics_frame
	Input.action_release("move_forward")
	Input.action_release("avatar_run")


func _check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FEHLT ") + what)
	if not ok:
		_fails += 1


func _shot(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(SHOTS_DIR + label + ".png")


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
