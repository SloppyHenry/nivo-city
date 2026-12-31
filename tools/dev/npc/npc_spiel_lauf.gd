extends Node
## Sequence for [code]npc_spiel.gd[/code].

const SHOTS := "res://.tmp/shots/npc/"
const WATCH_S := 25.0

## Longest wait for a knocked out person to stand again (ambulance wait plus treatment).
const UP_WITHIN := 110.0

var _fails := 0
var _modes: PlayerModeSwitch
var _city: CityLife
var _cam: Camera3D


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	if not await _boot():
		print("NPC ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam = Camera3D.new()
	_cam.fov = 45.0
	_city.add_child(_cam)
	await _wait(3.0)
	await _watch()
	if "szenen" in OS.get_cmdline_user_args():
		await _strike()
		await _scenes()
		return
	if "beobachten" in OS.get_cmdline_user_args():
		return
	await _studio()
	await _strike()
	await _parked()
	await _scenes()
	print("NPC ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _scenes() -> void:
	var scenes := (
		preload("res://tools/dev/npc/npc_szenen.gd").new(self, _cam, _city, _modes) as RefCounted
	)
	var gap: float = await scenes.call(&"brake")
	_check(gap > 0.0 and gap < INF, "KI-Auto bremst vor einem Menschen auf der Fahrbahn")
	var drive := get_tree().current_scene.get_node("DriveController") as DriveController
	_check(await scenes.call(&"crash", drive), "Zusammenstoß stößt das andere Auto weg")


## Where people are over a while: on asphalt without crossing, height against the ground.
func _watch() -> void:
	var roads := _city.walks.roads
	var seen := 0
	var on_road := 0
	var sunk := 0
	var worst := Vector3.INF
	var why := {}
	var down := 0
	var t_end := Time.get_ticks_msec() + int(WATCH_S * 1000.0)
	while Time.get_ticks_msec() < t_end:
		await _wait(1.0)
		for c: Citizen in _city.citizens.citizens:
			if not c.visible or c.body == null:
				continue
			seen += 1
			down += int(c.body.has_meta(&"ko"))
			var p := c.position
			if not c.brain.is_crossing() and roads.on_road(Vector2(p.x, p.z), p.y):
				on_road += 1
				_note(c, why)
			var y := _city.road.height_at(p.x, p.z, p.y)
			if not is_nan(y) and p.y < y - 0.12:
				sunk += 1
				worst = p
				if sunk <= 12:
					var near := roads.on_road(Vector2(p.x, p.z), p.y)
					var on := [
						c.brain.is_crossing(), near, c.leader != null, c.body.has_meta(&"ko")
					]
					print("  eingesunken %s Boden %.2f, quert/Asphalt/folgt/ko %s" % [p, y, on])
	for k: String in why:
		print("  auf Asphalt %s: %d, z. B. %s" % [k, why[k][0], why[k][1]])
	print("  Stichproben %d, auf Asphalt %d, eingesunken %d %s" % [seen, on_road, sunk, worst])
	_check(_city.citizens.crowd != null, "Simulation läuft in Rust")
	_check(down == 0, "kein KI-Auto fährt jemanden um")
	_check(seen > 500, "genug Leute beobachtet")
	_check(on_road < seen * 0.01, "unter 1 % der Leute auf der Fahrbahn")
	_check(sunk < seen * 0.01, "unter 1 % im Boden")


## Counts why someone is on the asphalt: how far from the walking links, what they do.
func _note(c: Citizen, why: Dictionary) -> void:
	var sg := _city.walks.graph
	var p := Vector2(c.position.x, c.position.z)
	var near := {false: INF, true: INF}
	for a: int in sg.nodes.size():
		if sg.nodes[a].distance_to(p) > 40.0:
			continue
		for b: int in sg.neighbors[a]:
			var q := Geometry2D.get_closest_point_to_segment(p, sg.nodes[a], sg.nodes[b])
			var zebra := sg.crossing_between(a, b) >= 0
			near[zebra] = minf(near[zebra], q.distance_to(p))
	var i := _city.citizens.citizens.find(c)
	var info: PackedInt32Array = _city.citizens.crowd.call(&"brain_info")
	var key := (
		"Zustand %d, Besuch %s, Gruppe %d, am Zebra %s, am Weg %s, Reaktion %d"
		% [
			info[i * 6],
			info[i * 6 + 1],
			info[i * 6 + 3],
			near[true] < 3.0,
			near[false] < 2.0,
			_react_of(i)
		]
	)
	var had: Array = why.get(key, [0, "%s %.1f m" % [p, near[false]]])
	why[key] = [int(had[0]) + 1, had[1]]


func _react_of(i: int) -> int:
	var st: PackedFloat32Array = _city.citizens.crowd.call(&"state")
	return int(st[i * int(ClassDB.class_get_integer_constant(&"CrowdSimNative", &"STRIDE")) + 25])


## All dodge movements next to each other.
func _studio() -> void:
	var av := _modes.avatar
	var who := _someone()
	var at := who.position + Vector3.UP * 0.02 if who != null else av.position
	av.visible = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var bodies: Array[CitizenBody] = []
	for i: int in 6:
		var b := CitizenBody.new()
		b.setup(CitizenProfileGenerator.generate(rng))
		av.get_parent().add_child(b)
		b.position = at + Vector3((i - 2.5) * 1.15, 0.0, 0.0)
		bodies.append(b)
	_look(at + Vector3(0.0, 1.5, 6.5), at + Vector3(0.0, 0.9, 0.0))
	await _wait(0.5)
	for k: int in 26:
		for i: int in bodies.size():
			bodies[i].animate(1.0 / 60.0, 0.0, false)
			bodies[i].react(CitizenReact.SCARED + i, 0.0)
		await get_tree().process_frame
		if k in [8, 14, 22]:
			await _shot("1_ausweichen_%d" % k)
	for b: CitizenBody in bodies:
		b.queue_free()
	av.visible = true


## Punches the nearest person until they lie, waits until they are up again.
func _strike() -> void:
	var strike := get_tree().current_scene.find_child("PlayerStrike", true, false) as PlayerStrike
	_check(strike != null, "Schlagen ist eingebaut")
	var who := _someone()
	if who == null or strike == null:
		_check(false, "jemand zum Schubsen da")
		return
	var results: Array[int] = []
	for n: int in 10:
		_stand_before(who)
		await _wait(0.1)
		_stand_before(who)
		_mouse(MOUSE_BUTTON_RIGHT if n == 0 else MOUSE_BUTTON_LEFT)
		await _wait(0.22)
		results.append(strike.last)
		await _shot("2_schlag_%d" % n)
		if strike.last == PlayerStrike.KNOCKED_OUT:
			break
		await _wait(0.6)
	print("  Ergebnisse %s" % [results])
	_check(PlayerStrike.KNOCKED_OUT in results, "Schläge führen zum K.O.")
	await _wait(1.5)
	_look(who.position + Vector3(2.0, 2.2, 2.6), who.position)
	await _wait(0.1)
	await _shot("3_ko")
	# Since the ambulance, someone knocked out may lie for up to 75 s until it has been.
	var waited := 0.0
	while who.body.has_meta(&"ko") and waited < UP_WITHIN:
		await _wait(1.0)
		waited += 1.0
	print("  steht nach %.0f s" % waited)
	_check(not who.body.has_meta(&"ko"), "steht wieder auf")
	_look(who.position + Vector3(2.0, 2.2, 2.6), who.position + Vector3.UP)
	await _shot("4_wieder_auf")


func _parked() -> void:
	var own := get_tree().current_scene.get_node("OwnCar") as OwnCar
	var best := Vector3.INF
	for p: Vector3 in own.city.poses:
		var d := Vector2(p.x, p.y).distance_to(_modes.spot())
		if d < Vector2(best.x, best.y).distance_to(_modes.spot()):
			best = p
	var y := _city.road.ground_at(best.x, best.y)
	var car := Vector3(best.x, y, best.y)
	var ahead := Vector3(sin(best.z), 0.0, cos(best.z))
	_look(car - ahead * 9.0 + Vector3.UP * 3.0, car + Vector3.UP * 0.5)
	await _wait(2.0)
	await _shot("5_parkendes_auto")


func _someone() -> Citizen:
	var best: Citizen = null
	for c: Citizen in _city.citizens.citizens:
		if not c.visible or c.brain.is_crossing() or not c.brain.moving:
			continue
		if best == null or _far(c) < _far(best):
			best = c
	return best


func _far(c: Citizen) -> float:
	return Vector2(c.position.x, c.position.z).distance_to(_modes.spot())


func _stand_before(c: Citizen) -> void:
	var h := Vector2(sin(c.rotation.y), cos(c.rotation.y))
	var at := Vector2(c.position.x, c.position.z) + h * 0.9
	_modes.avatar.place(at, atan2(-h.x, -h.y))
	var side := Vector3(h.y, 0.0, -h.x)
	_look(c.position + side * 4.0 + Vector3.UP * 1.6, c.position + Vector3.UP * 0.9)


func _mouse(button: MouseButton) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _look(from: Vector3, to: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(to)
	_cam.make_current()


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
		_city = w.find_child("CityLife", true, false) as CityLife
		var client := w.get_node_or_null("GameClient") as GameClient
		if _modes == null or _city == null or client == null or not client.state.welcomed:
			continue
		if _modes.avatar == null:
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
		return true
	return false


func _check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FEHLT ") + what)
	_fails += int(not ok)


func _shot(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(SHOTS + label + ".png")


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
