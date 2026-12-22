extends SceneTree
## Street life in the running game (single player): starts every street event near the player,
## talks to the person, then rain, a knock-out with ambulance and a night at the pub; one image
## each. Needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/start.gd -- res://tools/dev/bilder/strasse_shot.gd
## With the argument `nacht` only the ambulance and the night.
## Result: `.tmp/shots/strasse_<name>.png` and "STRASSE …" lines.

const START := 300
const EVENTS: Array[String] = ["musiker", "panne", "streit", "hund", "fahrgast"]
const TRIES := 40
## Codes of the simulation: place in front of a pub, reaction "drunk".
const PUB_DOOR := 16
const DRUNK := 15
const TALK := 5

var _f := 0
var _cam := Camera3D.new()
var _city: Node
var _crowd: Object
var _player: Node3D
var _host: Node


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_f += 1
	if _f == 1:  # a covered window would be throttled
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		DisplayServer.window_move_to_foreground()
	if _f == START:
		_run()
	return false


func _run() -> void:
	_city = current_scene.find_child("CityLife", true, false)
	_crowd = _city.get("citizens").get("crowd")
	var switch: Node = current_scene.get_node("PlayerModeSwitch")
	switch.call("put", _middle(), 0.0, PlayerModeSwitch.Mode.FUSS)
	_player = switch.get("avatar")
	_host = current_scene.get_node("GameHost")
	_city.add_child(_cam)
	_hours(14.0)
	print("STRASSE Spieler bei %s" % _player.global_position)
	var only := OS.get_cmdline_user_args().slice(1)
	for kind: int in EVENTS.size() if only.is_empty() else 0:
		await _event(kind)
	if only.is_empty():
		await _rain()
	await _ambulance()
	await _night()
	print("STRASSE fertig")
	quit()


## Where the person closest to the middle of the crowd stands.
func _middle() -> Vector2:
	var sum := Vector3.ZERO
	var list: Array = _city.get("citizens").get("citizens")
	for c: Node3D in list:
		sum += c.global_position / list.size()
	var best: Node3D = list[0]
	for c: Node3D in list:
		if c.global_position.distance_to(sum) < best.global_position.distance_to(sum):
			best = c
	return Vector2(best.global_position.x, best.global_position.z)


func _hours(h: float) -> void:
	var clock: Object = _host.call("server_core").get("clock")
	clock.set("seconds", fposmod(h - 21.0, 24.0) * 60.0)


func _weather(name: String) -> void:
	var clock: Object = _host.call("server_core").get("clock")
	var w: Dictionary = (clock.get("weather") as Dictionary).duplicate(true)
	w["jahreszeit"] = "sommer"
	w["manuell"] = {"lage": name, "ab": 0.0, "bis": -1.0}
	clock.set("weather", w)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _at() -> Vector2:
	return Vector2(_player.global_position.x, _player.global_position.z)


## Four views of the place of person [param i] in one image, [param back] m away.
func _shoot(i: int, name: String, back := 5.0) -> void:
	var c: Node3D = _city.get("citizens").get("citizens")[i]
	var sheet := Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	for k: int in 4:
		var a := c.rotation.y + 0.5 + k * PI / 2.0
		var eye := c.global_position + Vector3(sin(a) * back, 0.55 * back, cos(a) * back)
		_cam.look_at_from_position(eye, c.global_position + Vector3.UP * 0.7)
		_cam.make_current()
		for _n: int in 12:
			await process_frame
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(640, 360)
		sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(k % 2 * 640, k / 2 * 360))
	sheet.save_png("res://.tmp/shots/strasse_%s.png" % name)


## Person of the event of [param kind], -1 without one.
func _who(kind: int) -> int:
	var list: PackedFloat32Array = _crowd.call("street_events")
	for k: int in range(0, list.size(), 4):
		if int(list[k]) == kind:
			return int(list[k + 3])
	return -1


func _event(kind: int) -> void:
	var i := -1
	for _t: int in TRIES:
		if bool(_crowd.call("start_street_event", kind, _at())):
			await _wait(1.0)
			i = _who(kind)
			if i >= 0:
				break
		await _wait(0.5)
	await _wait(5.0)
	i = _who(kind)
	print("STRASSE %s: Person %d" % [EVENTS[kind], i])
	if i < 0:
		return
	print("STRASSE sagt: %s" % _crowd.call("ask_wish", "lokal", i))
	await _shoot(i, EVENTS[kind])


func _rain() -> void:
	_weather("regen")
	await _wait(25.0)
	var dry := -1
	var list: Array = _city.get("citizens").get("citizens")
	for i: int in list.size():
		var far: float = (list[i] as Node3D).global_position.distance_to(_player.global_position)
		if (list[i] as Node3D).visible and far < 70.0 and not list[i].get("brain").get("moving"):
			dry = i
	print("STRASSE Wetter: %s" % _host.call("server_core").get("clock").call("weather_now"))
	print("STRASSE Regen: Person %d" % dry)
	if dry >= 0:
		await _shoot(dry, "regen", 6.0)
	_weather("klar")


func _ambulance() -> void:
	await _wait(3.0)
	var i := await _run_over()
	print("STRASSE angefahren: %d" % i)
	if i < 0:
		return
	var there := false
	for k: int in 80:
		await _wait(1.0)
		var calls: PackedFloat32Array = _crowd.call("emergency_calls")
		var units: PackedFloat32Array = _city.get("vehicles").get("sim").call("emergency", calls)
		if k % 8 == 0:
			print("STRASSE Notruf %s Wagen %s" % [calls, units])
		if calls.is_empty() and k > 3:
			break
		if units.size() >= 4 and units[3] > 0.5 and not there:
			there = true
			await _shoot(i, "rettung", 10.0)
	print("STRASSE Rettung angekommen: %s" % there)


## A fast car hits one person after the other near the player until one stays down.
func _run_over() -> int:
	var list: Array = _city.get("citizens").get("citizens")
	for i: int in list.size():
		var c: Node3D = list[i]
		if not c.visible or c.global_position.distance_to(_player.global_position) > 60.0:
			continue
		for k: int in 20:
			var at := Vector2(c.global_position.x - 3.5 + k * 0.25, c.global_position.z)
			_crowd.call("set_car", at, PI / 2.0, Vector2(16.0, 0.0))
			await process_frame
		_crowd.call("clear_car")
		await _wait(0.5)
		if not (_crowd.call("emergency_calls") as PackedFloat32Array).is_empty():
			return i
	return -1


## The player walks over to the pub nearest to them.
func _go_to_pub() -> void:
	var spots: PackedFloat32Array = _crowd.call("place_spots")
	var best := Vector2.INF
	var pubs := 0
	for k: int in range(0, spots.size(), 3):
		if int(spots[k]) != PUB_DOOR:
			continue
		pubs += 1
		var at := Vector2(spots[k + 1], spots[k + 2])
		if at.distance_to(_at()) < best.distance_to(_at()):
			best = at
	print("STRASSE Kneipen: %d, nächste bei %s" % [pubs, best])
	if pubs > 0:
		var switch: Node = current_scene.get_node("PlayerModeSwitch")
		switch.call("put", best + Vector2(3.0, 0.0), 0.0, PlayerModeSwitch.Mode.FUSS)
		# People gather around the camera: it must not stay at the last scene.
		_cam.position = Vector3(best.x + 60.0, 12.0, best.y)
		_cam.make_current()


func _night() -> void:
	_hours(23.2)
	_go_to_pub()
	await _wait(5.0)
	var list: Array = _city.get("citizens").get("citizens")
	var pub := -1
	var drunk := -1
	for _t: int in 240:
		await _wait(1.0)
		var info: PackedInt32Array = _crowd.call("brain_info")
		var st: PackedFloat32Array = _crowd.call("state")
		var n := st.size() / list.size()
		for i: int in list.size():
			if info[i * 6 + 1] == PUB_DOOR and pub < 0 and int(st[i * n + 18]) == TALK:
				pub = i
				await _shoot(i, "kneipe")
			if int(st[i * n + 25]) == DRUNK and drunk < 0:
				drunk = i
				await _shoot(i, "betrunken")
		if pub >= 0 and drunk >= 0:
			break
		if _t % 30 == 0:
			var stats: PackedInt32Array = _crowd.call("place_stats")
			var acts := 0
			for i: int in list.size():
				acts += int(int(st[i * n + 25]) == DRUNK)
			var users := stats[stats.size() / 2 + PUB_DOOR]
			print("STRASSE Nacht: %d vor Kneipen, %d betrunken" % [users, acts])
	print("STRASSE Nacht: Kneipe %d, betrunken %d" % [pub, drunk])
