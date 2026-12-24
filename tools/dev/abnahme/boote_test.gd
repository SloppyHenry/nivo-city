extends SceneTree
## Acceptance pictures of the boats, played with real key events; night, play mode.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/boote_test.gd <args>
## With --headless the same run without pictures (rules only).
## Args: `editor` (test map boote_map.gd with bridge and quay wall) or `neontal`.
## `ohne`: only 20 s of play, nobody touches a boat. `kurz`: only the pictures in [KURZ].
## The second player is a guest on the same server over a [LocalLink]. Pictures:
## .tmp/shots/boote/. Untyped (--script).

const SHOTS := "res://.tmp/shots/boote/%s.png"
const DT := 1.0 / 60.0
const BOOT := 4
const FUSS := 1
const KURZ := ["liegeplatz", "schnelle_fahrt_seite", "kaimauer", "kaimauer_ausgestiegen"]

var _bm: Node = null
var _cam := Camera3D.new()
var _fails := 0
var _pre := ""
var _short := OS.get_cmdline_user_args().has("kurz")
var _guest: Object
var _guest_id := ""
var _msg: GDScript = load("res://src/game/net/game_message.gd")
var _query: GDScript = load("res://src/world/terrain/water/water_query.gd")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots/boote"))
	Engine.set_meta(&"weather_forced", "klar")
	_pre = "neontal" if OS.get_cmdline_user_args().has("neontal") else "editor"
	if _pre == "editor":
		load("res://src/build/maps/map_library.gd").set("root", "user://karten_boote_test")
		var src: Variant = load("res://src/world/maps/map_source.gd")
		src.set("active_dir", load("res://tools/dev/abnahme/boote_map.gd").call("create"))
		src.call("reset")
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	await _frames(60)
	_bm.get("visuals").overlay.visible = false
	_cam.fov = 60.0
	_cam.far = 3000.0
	_scene().add_child(_cam)
	_bm.call("enter_play")
	await _frames(150)
	var boats: Array = _fleet().get("boats")
	print("BOOTE KARTE %s, %d Orte" % [_bm.get("map").map_name, _bm.get("map").places.size()])
	check("Boote da", boats.size() >= 2, "%d" % boats.size())
	if OS.get_cmdline_user_args().has("ohne"):
		await _wait(20.0)
	elif boats.size() >= 2:
		await _berth(boats[0])
		if int(_modes().get("mode")) == BOOT:
			await _drive(boats[0])
		var headless := DisplayServer.get_name() == "headless"
		var banks := boats.slice(1) if headless else boats.slice(4, 5) if _short else []
		await load("res://tools/dev/abnahme/boote_ufer.gd").call("run", self, banks)
		if not _short:
			await _second_player(boats[1])
	print("BOOTE FERTIG fehler=%d" % _fails)
	quit()


## The boat at rest, then in from the bank with E.
func _berth(boat: Node3D) -> void:
	await _side(boat, "liegeplatz", Vector3(9, 4.5, 8))
	var bank: Vector3 = boat.physics.exit_spot(Vector2(0.35, 0.3))
	check("Liegeplatz am Ufer", bank.z == 1.0, "%s" % bank)
	_stand(Vector2(bank.x, bank.y))
	await _frames(60)
	await _save("vor_dem_einsteigen")
	var helm := root.find_child("BoatController", true, false)
	helm.client.rejected.connect(
		func(code: String, text: String) -> void: print("BOOTE ABGELEHNT %s: %s" % [code, text])
	)
	var fig: Node3D = _modes().get("avatar")
	var why := [helm.can_board(), helm.call("_reachable") != null, _modes().call("near_car")]
	print("BOOTE HELM kann, Boot in Reichweite, Auto: %s figur=%s" % [why, fig.position])
	await _tap(KEY_E)
	print("BOOTE HELM wartet=%.2f" % helm.get("_wait"))
	await _until(func() -> bool: return int(_modes().get("mode")) == BOOT, 3.0)
	check("eingestiegen", int(_modes().get("mode")) == BOOT, "")
	check("Bootskamera aktiv", _sv().get_camera_3d() == helm.view.camera, "")
	await _side(boat, "fahrer_im_boot", Vector3(4.5, 2.6, 3.5))
	await _side(boat, "fahrer_nah", Vector3(-2.8, 1.8, 1.6))


## Away from the bank, full throttle, a curve, under the bridge (editor map), out into water.
func _drive(boat: Node3D) -> void:
	var goal := Vector2(-250, 20) if _pre == "editor" else _middle(boat)
	_modes().call("put", goal, 0.0 if _pre == "editor" else _along(goal), BOOT)
	_key(KEY_W, true)
	await _wait(1.2)
	await _save("anfahren")
	if _pre == "editor":
		await _until(func() -> bool: return boat.position.z > 52.0, 12.0)
		await _save("unter_bruecke_kamera")
		await _until(func() -> bool: return boat.position.z > 60.0, 6.0)
		check("unter der Brücke", absf(boat.position.z - 60.0) < 12.0, "%s" % boat.position)
		await _side(boat, "unter_bruecke", Vector3(10, 2.5, -16), false)
		await _until(func() -> bool: return boat.position.z > 110.0, 12.0)
	else:
		await _wait(5.0)
	print("BOOTE TEMPO %.1f m/s bei %s" % [boat.physics.ahead, boat.position])
	await _save("schnelle_fahrt")
	await _side(boat, "schnelle_fahrt_seite", Vector3(9, 2.2, 3), false)
	_key(KEY_D, true)
	await _wait(0.7)
	await _save("kurve")
	await _side(boat, "kurve_seite", Vector3(8, 3.0, 8), false)
	_key(KEY_D, false)
	_key(KEY_W, false)
	await _wait(3.0)
	check("auf dem Wasser", _query.call("at", boat.position).call("wet"), "%s" % boat.position)
	await _tap(KEY_E)
	await _frames(60)
	check("ausgestiegen", int(_modes().get("mode")) == FUSS, "")
	var helm := root.find_child("BoatController", true, false)
	check("kann wieder einsteigen", helm.can_board(), "%.2f m" % helm.distance())
	var a: Node3D = _modes().get("avatar")
	print("BOOTE AUSSTIEG boot=%s figur=%s" % [boat.position, a.position])
	await _save("ausgestiegen")


## A guest boards the second boat over the server and drives; seen by the local player.
func _second_player(boat: Node3D) -> void:
	var ends: Array = load("res://src/game/net/local_link.gd").call("pair")
	_guest = ends[0]
	var host: Object = root.find_child("GameHost", true, false)
	host.call("server_hub").call("add_guest", ends[1])
	_guest_id = load("res://src/game/net/player_name.gd").call("id_of", "Ben")
	_guest.call("send_request", _msg.call("hello", 1, _guest_id, "Ben", ""))
	await _frames(20)
	var at: Vector2 = boat.physics.position
	var bank: Vector3 = boat.physics.exit_spot(Vector2(0.35, 0.3))
	_send(Vector2(bank.x, bank.y), 0.0, FUSS)
	await _frames(20)
	var board: GDScript = load("res://src/game/net/boat_message.gd")
	_guest.call("send_request", board.call("board", 3, _guest_id, boat.nr))
	await _frames(20)
	check("Ben am Steuer", str(boat.driver) == _guest_id, str(boat.driver))
	_stand(Vector2(bank.x, bank.y))
	var yaw: float = boat.physics.yaw
	var to := Vector2(-250, at.y) if _pre == "editor" else _middle(boat)
	var way := Vector2(sin(yaw), cos(yaw))
	var speed := 1.0
	var worst := 0.0
	var before := boat.position
	for i: int in 240:
		speed = minf(speed + 0.04, 9.0)
		at += way * speed * DT + (to - at).project(way.orthogonal()) * 0.01
		if i % 6 == 0:
			_send(at, yaw, BOOT)
		if i == 150:
			await _side(boat, "zweiter_spieler", Vector3(7, 3.0, 6), false)
		await process_frame
		if i > 60 and i != 151:
			worst = maxf(worst, boat.position.distance_to(before))
		before = boat.position
	check("Bens Boot fährt mit", boat.physics.position.distance_to(at) < 6.0, "%s" % at)
	check("ohne Sprünge", worst < 1.5, "%.2f m je Bild" % worst)
	await _side(boat, "zweiter_spieler_nah", Vector3(-3.0, 1.9, 2.0), false)
	_send(at, yaw, FUSS)
	await _frames(40)
	check("Ben ist ausgestiegen", str(boat.driver).is_empty(), "")


## The figure at [param at], on foot; its car stays where it was (`put` takes it along).
func _stand(at: Vector2) -> void:
	var car: Node3D = _modes().get("_drive").car
	var was := Vector3.ZERO if car == null else car.position
	_modes().call("put", at, 0.0, FUSS)
	if car != null:
		car.call("place", Vector2(was.x, was.z), 0.0)
	_modes().get("avatar").call("place", at, 0.0)  # `put` made way for the car


func _send(at: Vector2, yaw: float, mode: int) -> void:
	_guest.call("send_request", _msg.call("movement", 2, _guest_id, at, yaw, mode))
	_guest.call("poll")


## Middle of the water around [param boat]: the deepest point within 40 m.
func _middle(boat: Node3D) -> Vector2:
	var best: Vector2 = boat.physics.position
	var deep := 0.0
	for x: int in range(-40, 41, 4):
		for z: int in range(-40, 41, 4):
			var p: Vector2 = boat.physics.position + Vector2(x, z)
			var free: bool = boat.physics.fits(p, boat.physics.yaw)
			var d: float = _query.call("at", p).depth
			if free and d > deep + 0.05:
				deep = d
				best = p
	return best


## Heading with the longest way over water from [param p].
func _along(p: Vector2) -> float:
	var best := 0.0
	var far := 0
	for i: int in 24:
		var yaw := i * TAU / 24.0
		var n := 0
		while n < 60 and _query.call("at", p + Vector2(sin(yaw), cos(yaw)) * n * 5.0).depth > 1.0:
			n += 1
		if n > far:
			far = n
			best = yaw
	return best


func _side(body: Node3D, name: String, off: Vector3, settle := true) -> void:
	var back := _sv().get_camera_3d()
	_cam.make_current()
	for i: int in 30 if settle else 3:
		var at := body.global_position
		var turned := off.rotated(Vector3.UP, body.rotation.y)
		_cam.look_at_from_position(at + turned, at + Vector3(0, 0.8, 0), Vector3.UP)
		await process_frame
	await _save(name)
	if is_instance_valid(back):
		back.make_current()


func _save(name: String) -> void:
	print("BOOTE BILD %s modus=%s" % [name, _modes().get("mode")])
	var water: GDScript = load("res://tools/dev/abnahme/boote_wasser.gd")
	water.call("camera_above", self, name)
	if name in ["liegeplatz", "schnelle_fahrt_seite"]:
		var boat: Node3D = _fleet().get("boats")[0]
		water.call("measure", self, boat, name)
		water.call("open_sky", self, boat)
	if DisplayServer.get_name() == "headless":
		return
	if _short and name not in KURZ:
		return
	await RenderingServer.frame_post_draw
	_sv().get_texture().get_image().save_png(SHOTS % ("%s_%s" % [_pre, name]))


func _key(code: Key, on: bool) -> void:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.keycode = code
	k.pressed = on
	Input.parse_input_event(k)


func _tap(code: Key) -> void:
	_key(code, true)
	await _frames(3)
	_key(code, false)


## Game time, not pictures: the software renderer is slow.
func _wait(secs: float) -> void:
	await create_timer(secs, true, true).timeout


func _until(done: Callable, secs: float) -> void:
	for i: int in int(secs / DT):
		if done.call():
			return
		await physics_frame


func _fleet() -> Node:
	return root.find_child("BoatFleet", true, false)


func _modes() -> Node:
	return root.find_child("PlayerModeSwitch", true, false)


func _sv() -> SubViewport:
	return _bm.get("_sv")


func _scene() -> Node3D:
	return _sv().get_node("Scene3D")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func check(what: String, ok: bool, info: String) -> void:
	print("BOOTE %s %s  %s" % ["OK" if ok else "FEHLER", what, info])
	if not ok:
		_fails += 1
