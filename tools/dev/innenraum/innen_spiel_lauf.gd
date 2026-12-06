extends Node
## Sequence for [code]innen_spiel.gd[/code]: real figure, real input actions.

const HITCH_MS := 33.0
const LOBBY: Array[Vector3] = [Vector3(1.8, 0, -5.0), Vector3(1.8, 0, -2.1), Vector3(0.5, 0, -2.1)]
const MODEL := "hochhaeuser/mt_wohn"

var photos := true
var _frames := PackedFloat32Array()
var _frame_t := 0
var _lines: Array[String] = []
var _modes: PlayerModeSwitch = null
var _game: InteriorGame = null
var _site := -1


func start(with_photos: bool) -> void:
	photos = with_photos
	if not await _boot():
		print("INNEN SPIEL ERGEBNIS FEHLER: Welt/Figur/Gebäude nicht bereit")
		return
	var s := _game.streamer
	var door := s.door_world(_site)
	var out := s.door_outward(_site)
	print("Gebäude ", _site, " von ", _game.site_count(), " Tür ", door.snapped(Vector3.ONE * 0.1))
	_modes.put(Vector2(door.x + out.x * 12.0, door.z + out.z * 12.0), atan2(-out.x, -out.z), 1)
	await _wait(2.0)
	# Approach cold: forget room and model, then everything loads while walking.
	_take()
	s.close(_site)
	s.loader.drop_model(MODEL)
	await _go(door + out * 3.0)
	await _shot("1_vor_tuer")
	await _go(door)
	await _shot("2_tuer")
	await _go(door - out * 1.6)
	await _wait(0.8)
	await _shot("3_innen")
	await _guest_shot(door - out * 4.0 + out.cross(Vector3.UP) * 1.3)
	_section("annaehern_betreten", _stuck(door - out * 1.6))
	await _lift_trip()
	await _apartment()
	await _walk_out(door, out)
	print("MESSUNG echtes Spiel (Abschnitt | Bilder | max ms | > 33 ms | Hinweis)")
	for l: String in _lines:
		print("  ", l)
	print("INNEN SPIEL ERGEBNIS fertig")


func _boot() -> bool:
	for i: int in 3000:
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or not w.has_node("InteriorGame"):
			continue
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_game = w.get_node("InteriorGame") as InteriorGame
		if WorldLoadScreen.is_active() or i < 200:
			continue
		_site = _first_site()
		if _site >= 0:
			return true
		if i % 300 == 0:
			print("warte: Orte %d, Modus %d" % [_game.site_count(), _modes.mode])
	var w := get_tree().current_scene
	var gs := w.get_node_or_null("GameSession")
	print(
		(
			"Szene %s IG %s GS %s boot %s Lade %s"
			% [
				w.name,
				w.has_node("InteriorGame"),
				gs != null,
				gs != null and gs.is_booting(),
				WorldLoadScreen.is_active()
			]
		)
	)
	var b := get_tree().current_scene.get_node("PixelViewport/SubViewport/Scene3D/Buildings")
	var names: Array[String] = []
	for c: Node in b.get_children():
		if String(c.name).contains("mt_") or String(c.name).contains("hochh"):
			names.append(String(c.name))
	print("Stapel: ", b.get_child_count(), " ", names.slice(0, 12))
	return false


func _first_site() -> int:
	for i: int in _game.site_count():
		if _game.streamer.site_key(i) == MODEL:
			return i
	return -1


func _lift_trip() -> void:
	var room := _game.streamer.room_of(_site)
	var lift := room.lifts[0]
	_take()
	for p: Vector3 in LOBBY:
		await _go(room.to_global(p))
	await _go(room.to_global(lift.position))
	var av := _modes.avatar
	print(
		(
			"Kabine: lift_at %d, Figur %s, Ort %s, Ziel %s"
			% [
				room.lift_at(room.to_local(av.position)),
				av.position.snapped(Vector3.ONE * 0.1),
				_game.place,
				room.to_global(lift.position).snapped(Vector3.ONE * 0.1)
			]
		)
	)
	_section("lobby_zur_kabine", _stuck(room.to_global(lift.position)))
	var f := room.to_global(Vector3.ZERO) - room.to_global(lift.facing)
	_modes.avatar.camera.yaw = atan2(-f.x, -f.z) + PI
	await _wait(0.6)
	await _shot("4_kabine")
	_take()
	print("Tastenfeld auf @%d" % Time.get_ticks_msec())
	await _tap("interact")
	await _wait(0.5)
	var panel := lift.panel
	panel.move(1, 1)
	await _wait(0.3)
	await _shot("5_tastenfeld")
	panel.selected = 5
	panel.press()
	await _arrived()
	await _wait(0.8)
	await _shot("6_etage_5")
	_section("aufzug_e5", "Etage %d, Ort %s" % [room.current_floor, _game.place])
	_take()
	await _tap("interact")
	await _wait(0.3)
	lift.panel.selected = 0
	lift.panel.press()
	await _arrived()
	await _wait(0.5)
	_section("aufzug_e0", "Etage %d" % room.current_floor)


## Image with another player in the lobby (display as from `mitspieler`; the network
## itself is checked by gi_e2e.sh).
func _guest_shot(p: Vector3) -> void:
	var others := get_tree().current_scene.get_node_or_null(
		"PixelViewport/SubViewport/Scene3D/RemotePlayers"
	)
	if others == null or not photos:
		return
	var face := atan2(p.x - _modes.avatar.position.x, p.z - _modes.avatar.position.z) + PI
	var entry := {"id": "gast", "name": "Ben", "x": p.x, "z": p.z, "yaw": face, "modus": 1}
	for i: int in 8:
		others.call("show_players", [entry])
		await get_tree().process_frame
	await _wait(0.6)
	await _shot("3b_mitspieler_lobby")
	others.call("show_players", [])


## Key W: fade, apartment, to the apartment door, F: back into the cabin.
func _apartment() -> void:
	var home := _game.home
	_take()
	await _tap("interact")
	await _wait(0.3)
	var room := _game.streamer.room_of(_site)
	var panel := room.lifts[0].panel
	panel.selected = panel.floors
	panel.press()
	await _until(func() -> bool: return home.is_inside() and not home.busy)
	await _wait(0.8)
	await _shot("8_wohnung")
	var flat := home.room()
	var inside_place := _game.place
	if flat != null:
		await _go(flat.to_global(flat.door_point() - flat.door_outward() * 0.9))
	await _shot("9_wohnungstuer")
	await _tap("interact")
	await _until(func() -> bool: return not home.is_inside() and not home.busy)
	await _wait(0.5)
	var back := room.lift_at(room.to_local(_modes.avatar.position)) >= 0
	_section("wohnung", "Ort drin %s, zurück in der Kabine %s" % [inside_place, back])


func _until(done: Callable) -> void:
	var t_end := Time.get_ticks_msec() + 20000
	while not done.call() and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame


## Waits for the elevator to arrive, 15 s at most.
func _arrived() -> void:
	var t_end := Time.get_ticks_msec() + 15000
	var done := [false]
	var mark := func(_s: int, _f: int) -> void: done[0] = true
	_game.streamer.lift_arrived.connect(mark, CONNECT_ONE_SHOT)
	while not done[0] and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
	if not done[0]:
		_game.streamer.lift_arrived.disconnect(mark)
		print("Aufzug kam nicht an")


func _walk_out(door: Vector3, out: Vector3) -> void:
	var room := _game.streamer.room_of(_site)
	_take()
	for i: int in range(LOBBY.size() - 1, -1, -1):
		await _go(room.to_global(LOBBY[i]))
	await _go(door - out * 1.2)
	await _go(door + out * 8.0)
	await _wait(0.5)
	await _shot("7_wieder_draussen")
	_section("verlassen", "Ort %s%s" % [_game.place, _stuck(door + out * 8.0)])


## Walks with the real walk action: camera in the target direction, then forward.
func _go(goal: Vector3) -> void:
	var t_end := Time.get_ticks_msec() + 20000
	var av := _modes.avatar
	while Time.get_ticks_msec() < t_end:
		var d := goal - av.position
		if Vector2(d.x, d.z).length() < 0.35:
			break
		av.camera.yaw = atan2(d.x, d.z)
		Input.action_press("move_forward")
		await get_tree().physics_frame
	Input.action_release("move_forward")


func _tap(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	ev = InputEventAction.new()
	ev.action = action
	Input.parse_input_event(ev)
	await get_tree().process_frame


func _stuck(goal: Vector3) -> String:
	var p := _modes.avatar.position
	var d := Vector2(p.x - goal.x, p.z - goal.z).length()
	return "" if d < 0.6 else "HÄNGT bei %s" % p.snapped(Vector3.ONE * 0.1)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _frame_t > 0:
		_frames.append((now - _frame_t) / 1000.0)
		if now - _frame_t > 33000 and _modes != null and _modes.avatar != null:
			var r := _game.streamer.room_of(_site) if _site >= 0 else null
			print(
				(
					"LANGSAM %.1f ms @%d Etage %s Fahrt %s Lader %s"
					% [
						(now - _frame_t) / 1000.0,
						Time.get_ticks_msec(),
						r.current_floor if r != null else -1,
						_game.streamer.is_riding(),
						_game.streamer.loader.is_busy()
					]
				)
			)
	_frame_t = now


func _take() -> void:
	_frames = PackedFloat32Array()


func _section(label: String, note := "") -> void:
	var worst := 0.0
	var hitches := 0
	for f: float in _frames:
		worst = maxf(worst, f)
		hitches += int(f > HITCH_MS)
	_lines.append("%s | %d | %.1f | %d | %s" % [label, _frames.size(), worst, hitches, note])
	_take()


func _shot(label: String) -> void:
	if not photos:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png("user://innen_spiel/%s.png" % label)
	_frame_t = 0


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
