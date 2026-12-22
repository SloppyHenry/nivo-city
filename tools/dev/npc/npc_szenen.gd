extends RefCounted
## Staged street scenes for [code]npc_spiel_lauf.gd[/code]: someone lies on the road and an
## AI car brakes; the own car runs into an AI car.

const TRIES := 12

var _host: Node
var _cam: Camera3D
var _city: CityLife
var _modes: PlayerModeSwitch


func _init(host: Node, cam: Camera3D, city: CityLife, modes: PlayerModeSwitch) -> void:
	_host = host
	_cam = cam
	_city = city
	_modes = modes


## Knocks people onto the lane of a coming car until one has to brake: smallest distance (m)
## from its front to the person after it stopped, INF if it never came to that.
func brake() -> float:
	for n: int in TRIES:
		var pair := await _find_pair()
		if pair.is_empty():
			break
		var v: Vehicle = pair[0]
		var c: Citizen = pair[1]
		await _knock(c, v, 1.6 + 0.4 * float(n % 5))
		var gap := await _follow(v, c)
		if gap < INF:
			return gap
	return INF


## [car, person beside its lane 20 to 45 m ahead], waiting up to 20 s for one.
func _find_pair() -> Array:
	var t_end := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < t_end:
		for v: Vehicle in _city.vehicles.vehicles:
			if v.driver.speed < 5.0:
				continue
			for c: Citizen in _city.citizens.citizens:
				if not c.visible or c.leader != null or c.body == null or c.body.has_meta(&"ko"):
					continue
				var r := _rel(v, c)
				if r.y > 20.0 and r.y < 45.0 and absf(r.x) < 6.0:
					return [v, c]
		await _host.get_tree().physics_frame
	return []


## Person in the frame of the car: x to its side, y ahead (m).
static func _rel(v: Vehicle, c: Citizen) -> Vector2:
	var d := c.position - v.position
	var f := Vector2(sin(v.rotation.y), cos(v.rotation.y))
	return Vector2(d.x * f.y - d.z * f.x, d.x * f.x + d.z * f.y)


func _knock(c: Citizen, v: Vehicle, hard: float) -> void:
	var x := _rel(v, c).x
	var f := Vector2(sin(v.rotation.y), cos(v.rotation.y))
	var to := Vector2(f.y, -f.x) * -signf(x)
	var crowd: Object = _city.citizens.crowd
	for k: int in 3:
		var at := Vector2(c.position.x, c.position.z)
		var vel := to * clampf(2.0 + absf(x) * hard, 4.0, 16.0)
		crowd.call(&"set_car", at, to.angle_to(Vector2.DOWN), vel)
		await _host.get_tree().physics_frame
	crowd.call(&"clear_car")


func _follow(v: Vehicle, c: Citizen) -> float:
	var start := v.driver.speed
	for k: int in 480:
		await _host.get_tree().physics_frame
		var r := _rel(v, c)
		var gap := r.y - v.half_length()
		if k > 70 and (absf(r.x) > 1.4 or r.y < 0.0):
			print("  Versuch daneben: seitlich %.1f m, voraus %.1f m" % [r.x, r.y])
			return INF
		var side := v.global_basis * Vector3(7.0, 3.0, 2.0)
		_cam.global_position = v.global_position + side
		_cam.look_at(v.global_position.lerp(c.global_position, 0.6))
		_cam.make_current()
		if k == 45:
			await _shot("6_bremsen_vorher")
		if k > 70 and v.driver.speed < 0.3 and gap < 8.0:
			print("  gebremst von %.1f m/s, steht %.1f m vor der Person" % [start, gap])
			await _shot("6_bremsen_steht")
			return gap
	return INF


## Drives the own car into the back of a moving AI car; true if that one was knocked away.
func crash(drive: DriveController) -> bool:
	if not drive.resume_own():
		print("  eigenes Auto fehlt")
		return false
	await _host.get_tree().physics_frame
	for n: int in TRIES:
		var v := _moving_car()
		if v == null:
			await _host.get_tree().create_timer(1.0).timeout
			continue
		var f := Vector2(sin(v.rotation.y), cos(v.rotation.y))
		var at := Vector2(v.position.x, v.position.z) - f * (v.half_length() + 9.0)
		drive.car.place(at, v.rotation.y)
		drive.car.physics.speed = 20.0
		var i := _city.vehicles.vehicles.find(v)
		for k: int in 90:
			await _host.get_tree().physics_frame
			var back := Vector3(f.x, 0.0, f.y) * 13.0
			_cam.global_position = v.global_position - back + Vector3.UP * 5.0
			_cam.look_at(v.global_position)
			_cam.make_current()
			var hit := drive.impact.knocked
			if i < hit.size() and hit[i] > 0:
				await _shot("7_zusammenstoss")
				await _host.get_tree().create_timer(0.5).timeout
				await _shot("7_zusammenstoss_danach")
				var own := drive.car.physics.speed
				print("  Zusammenstoß: eigenes Auto 20,0 -> %.1f m/s, %s" % [own, v.typ])
				return true
	return false


func _moving_car() -> Vehicle:
	for v: Vehicle in _city.vehicles.vehicles:
		if v.driver.speed > 5.0 and not BusModels.is_bus(v.typ):
			return v
	return null


func _shot(label: String) -> void:
	await _host.call(&"_shot", label)
