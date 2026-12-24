extends Node
## Sequence for [code]moebel_spiel.gd[/code].

const SHOTS := "res://.tmp/shots/moebel/"
const KEY := "oeffentlich/post"
const HOUSE := "res://tools/dev/innenraum/testhaus.gd"
## Seconds the clock is moved on at a time until it is noon.
const STEP := 10.0
const DT := 1.0 / 60.0

var _fails := 0
var _modes: PlayerModeSwitch
var _use: NightUse
var _cam := Camera3D.new()
var _host: GameHost
var _house: GDScript = load(HOUSE)
var _scene: PackedScene


func swap_house() -> void:
	_scene = _house.call(&"put", null, KEY)


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	if not await _boot():
		print("MOEBEL ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam.fov = 65.0
	_use.life.add_child(_cam)
	var v := _venue()
	_check(v != null, "Testhaus mit Plätzen in der Stadt")
	if v != null:
		await _enter(v)
		await _guests(v)
		await _take_place(v, "sitz", Vector3(1.7, 1.5, -1.6))
		await _take_place(v, "liege", Vector3(1.9, 1.7, -1.9))
		await _play(v, "Klavier", v.stands.size() - 2, 1.0)
		await _play(v, "Orgel", v.stands.size() - 1, -1.0)
		await _swim(v)
	print("MOEBEL ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _boot() -> bool:
	var end := Time.get_ticks_msec() + 600000
	var i := 0
	while Time.get_ticks_msec() < end:
		i += 1
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or not w.has_node("InteriorGame"):
			continue
		var cat := (w.get_node("InteriorGame") as InteriorGame).streamer.loader.catalog
		if cat.has(KEY) and absf(float(cat.entry(KEY)["tueren"][0]["pos"].x) + 5.0) > 0.01:
			_scene = _house.call(&"put", cat, KEY)
		if WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
		_use = w.get_node_or_null("NachtNutzen") as NightUse
		_host = w.get_node_or_null("GameHost") as GameHost
		if _modes == null or _use == null or not _use.client.state.welcomed:
			continue
		if _modes.avatar == null:
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
		return true
	return false


func _venue() -> NightVenues.Venue:
	for v: NightVenues.Venue in _use.venues.list:
		if v.model == KEY:
			return v
	return null


func _enter(v: NightVenues.Venue) -> void:
	_noon()
	_put(v.xf * Vector3(-5.0, 0.0, -9.0), v)
	_look(v.xf * Vector3(3.0, 3.0, -16.0), v.xf * Vector3(-1.0, 1.5, 0.0))
	var end := Time.get_ticks_msec() + 30000
	while not _use.life.open_rooms().has(v.id) and Time.get_ticks_msec() < end:
		await _wait(0.2)
	_check(_use.life.open_rooms().has(v.id), "Raum geladen")
	await _wait(1.0)
	await _shot("0_aussen")
	await _walk_to(v.xf * Vector3(-5.0, 0.0, -4.0))
	_look(v.xf * Vector3(-7.3, 2.9, -5.3), v.xf * Vector3(2.0, 0.0, 2.0))
	await _wait(1.5)
	await _shot("1_raum")


## By day citizens sit on some of the seats.
func _guests(v: NightVenues.Venue) -> void:
	var seen := 0
	for k: int in 12:
		seen = maxi(seen, _use.life.people(v).size() / 4)
		if seen > 0:
			break
		_host.server_core().clock.seconds += 180.0
		await _wait(1.0)
	_check(seen > 0, "Bürger sitzen im Haus")
	_look(v.xf * Vector3(-7.4, 2.1, 1.4), v.xf * Vector3(-4.4, 0.7, -1.6))
	await _wait(1.5)
	await _shot("2_buerger")


func _take_place(v: NightVenues.Venue, art: String, eye: Vector3) -> void:
	var i := _free(v, art)
	_check(i >= 0, "freier Platz: " + art)
	if i < 0:
		return
	var turn := Basis(Vector3.UP, deg_to_rad(float(v.stands[i]["rot"])))
	var seat: Vector3 = v.stands[i]["polster"]
	var beside := turn * (Vector3(0.75, 0.0, -0.2) if art == "liege" else Vector3(0.1, 0.0, -0.55))
	_put(v.xf * (Vector3(seat.x, 0.25, seat.z) + beside), v)
	await _wait(0.5)
	_check(_use.wants_key(), "%s: Hinweis „%s“" % [art, _use._verb])
	_key()
	await _wait(2.0)
	_check(_use.is_seated(), art + ": benutzt")
	_look(v.xf * (seat + turn * eye), v.xf * (seat + Vector3.UP * 0.25))
	await _wait(0.6)
	await _shot("3_" + art)
	_modes.avatar.camera.make_current()
	_hud(true)
	await _wait(0.4)
	await _shot("3_%s_spielkamera" % art)
	_hud(false)
	_check(_use.escape_close(), art + ": Esc steht auf")
	await _wait(0.8)
	_check(not _use.is_seated(), art + ": wieder frei")


## At an instrument of the list, whose player looks to [param side] on z: keys sound, a piece
## plays by itself, standing up ends every tone.
func _play(v: NightVenues.Venue, kind: String, i: int, side: float) -> void:
	var seat: Vector3 = v.stands[i]["polster"]
	var play := (
		get_tree().current_scene.find_child("InstrumentSpiel", true, false) as InstrumentPlay
	)
	_put(v.xf * Vector3(seat.x + 0.6, 0.25, seat.z - 0.2 * side), v)
	await _wait(0.5)
	_check(_use._verb == kind + " spielen", "%s: Hinweis „%s“" % [kind, _use._verb])
	_key()
	await _wait(2.0)
	_check(play.is_open(), kind + ": Tasten offen")
	if not play.is_open():
		return
	for code: Key in [KEY_Q, KEY_E, KEY_T]:
		_press(code, true)
	await _wait(0.5)
	_check(play._voice.held() == PackedInt32Array([60, 64, 67]), "C-Dur %s" % play._voice.held())
	var fig := _modes.avatar.body
	for bone: String in ["Hips", "Hand.L", "Hand.R"]:
		var at := v.xf.affine_inverse() * fig.bone_position(bone)
		print("MOEBEL %s zum Sitz %s" % [bone, at - seat])
	for i_bus: int in AudioServer.bus_count:
		var peak := AudioServer.get_bus_peak_volume_left_db(i_bus, 0)
		print("MOEBEL Bus %s %.1f dB" % [AudioServer.get_bus_name(i_bus), peak])
	var loud := AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index(kind), 0)
	_check(loud > -50.0, "%s klingt (%.1f dB)" % [kind, loud])
	for shot: Array in [["seite", 1.9, 1.5, -0.2], ["hinten", -1.1, 1.7, -1.7]]:
		_look(
			v.xf * (seat + Vector3(shot[1], shot[2] - 0.7, shot[3] * side)),
			v.xf * (seat + Vector3(0, 0.4, 0.3 * side))
		)
		await _wait(0.4)
		await _shot("3_%s_%s" % [kind.to_lower(), shot[0]])
	_modes.avatar.camera.make_current()
	_hud(true)
	await _wait(0.4)
	await _shot("3_%s_spielkamera" % kind.to_lower())
	for code: Key in [KEY_Q, KEY_E, KEY_T]:
		_press(code, false)
	_press(KEY_ENTER, true)
	_press(KEY_ENTER, false)
	await _wait(2.5)
	_check(play._voice.is_sounding(), "Stück spielt")
	await _shot("3_%s_stueck" % kind.to_lower())
	var voice := play._voice
	_press(KEY_F, true)
	await _wait(1.0)
	_check(not _use.is_seated() and not play.is_open(), kind + ": aufgestanden")
	_check(not is_instance_valid(voice), "kein Ton hängt")
	_hud(false)


func _press(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _swim(v: NightVenues.Venue) -> void:
	var av := _modes.avatar
	_put(v.xf * Vector3(0.3, 0.25, 4.6), v)
	_look(v.xf * Vector3(5.8, 2.4, -4.4), v.xf * Vector3(1.6, -0.2, 2.2))
	await _wait(0.8)
	await _shot("4_becken")
	await _walk_to(v.xf * Vector3(0.3, 0.0, 2.3), 200)
	await _shot("5_stufen")
	await _walk_to(v.xf * Vector3(2.6, 0.0, 0.2), 500)
	_check(av.swim.posture == AvatarSwim.Posture.SWIM, "schwimmt (%.2f m)" % av.position.y)
	await _shot("6_schwimmen")
	_look(v.xf * Vector3(3.6, 0.55, 3.2), v.xf * Vector3(2.4, 0.05, 0.0))
	await _wait(0.4)
	await _shot("7_wasserhoehe")
	_look(v.xf * Vector3(-3.0, 2.2, 5.3), v.xf * Vector3(-5.0, 0.1, 3.4))
	await _wait(0.4)
	await _shot("8_whirlpool")
	_look(v.xf * Vector3(6.6, 2.2, -4.8), v.xf * Vector3(2.6, 0.2, -2.0))
	await _walk_to(v.xf * Vector3(2.6, 0.0, -3.6), 700)
	_check(av.swim.posture == AvatarSwim.Posture.DRY, "wieder draußen (%.2f m)" % av.position.y)
	await _shot("9_heraus")


func _free(v: NightVenues.Venue, art: String) -> int:
	var busy := {}
	var guests := _use.life.people(v)
	for k: int in range(0, guests.size(), 4):
		busy[int(guests[k])] = true
	for i: int in v.stands.size():
		if str(v.stands[i]["art"]) == art and not busy.has(i):
			return i
	return -1


## Lets the figure walk to [param goal] step by step, as the keys would.
func _walk_to(goal: Vector3, steps := 900) -> void:
	var av := _modes.avatar
	av.set_physics_process(false)
	for k: int in steps:
		var way := Vector2(goal.x - av.position.x, goal.z - av.position.z)
		if way.length() < 0.12:
			break
		av.step(DT, way.normalized(), false)
		if k % 2 == 0:
			await get_tree().process_frame
	av.set_physics_process(true)


func _noon() -> void:
	var clock := _host.server_core().clock
	clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	for k: int in 400:
		if absf(SaveGame.clock_hours(clock.seconds, _use.client.state.day) - 12.0) < 1.0:
			return
		clock.seconds += STEP


func _put(at: Vector3, v: NightVenues.Venue) -> void:
	_use.client.jump_next = true
	_modes.avatar.position.y = at.y
	_modes.avatar.place(Vector2(at.x, at.z), v.xf.basis.get_euler().y)


func _key() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = down
		Input.parse_input_event(event)


func _look(from: Vector3, to: Vector3) -> void:
	_hud(false)
	_cam.look_at_from_position(from, to)
	_cam.make_current()


func _hud(on: bool) -> void:
	(get_tree().current_scene.get_node("Hud") as CanvasLayer).visible = on


func _check(good: bool, what: String) -> void:
	_fails += int(not good)
	print("%s %s" % ["ok  " if good else "FEHLT", what])


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(SHOTS + label + ".png")


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
