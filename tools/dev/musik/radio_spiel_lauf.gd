extends Node
## Sequence for [code]radio_spiel.gd[/code]. The server's wall clock is moved instead of waiting
## for whole tracks; downloads and playback are real.

const SHOTS := "user://radio_spiel/%s.png"
const CHANGES := 4

var _world: Node
var _modes: PlayerModeSwitch
var _client: GameClient
var _core: ServerCore
var _player: AudioStreamPlayer
var _radio: Node
var _shift := 0
var _fails := 0


func start() -> void:
	if not await _boot():
		print("RADIO SPIEL ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_core.wall_clock = func() -> int: return int(Time.get_unix_time_from_system()) + _shift
	_check(not _player.playing, "zu Fuß ohne Kopfhörer still")
	_shift += 1200
	await _into_a_car()
	_check(await _until(_sounds, 15.0), "Radio spielt nach stiller Zeit im Auto: %s" % _track())
	await _changes("Auto")
	for wish: Array in [
		["Punkt", KEY_PERIOD], ["Komma", KEY_COMMA], ["LB", JOY_BUTTON_LEFT_SHOULDER]
	]:
		var before := _station()
		_press(wish[1], wish[0] == "LB")
		await _until(func() -> bool: return _station() != before, 4.0)
		_check(_station() != before, "%s: %s -> %s" % [wish[0], before, _station()])
		await _until(_plays_the_state, 10.0)
		_check(_plays_the_state(), "neuer Sender klingt: %s" % _track())
	await _shot("1_auto_radio")
	await _on_foot()
	await _at_home()
	print("RADIO SPIEL ERGEBNIS %s" % ("OK" if _fails == 0 else "%d FEHLER" % _fails))


## Moves the clock to just before the end of the track, [constant CHANGES] times.
func _changes(where: String) -> void:
	for i in CHANGES:
		var before := _track()
		var rest := int(_client.state.music.get("rest_ms", 0))
		_shift += maxi(rest / 1000 - 3, 0)
		var t := Time.get_ticks_msec()
		await _until(func() -> bool: return _track() != before, 12.0)
		await _until(_plays_the_state, 10.0)
		var ok := _track() != before and _plays_the_state()
		_check(
			ok,
			(
				"%s, Titelwechsel %d nach %.1f s: %s -> %s"
				% [where, i + 1, (Time.get_ticks_msec() - t) / 1000.0, before, _track()]
			)
		)
		await _wait(1.0)
		_check(_player.playing, "  spielt weiter")


func _on_foot() -> void:
	_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
	await _wait(2.0)
	_check(not _player.playing, "ausgestiegen: still")
	_phone({"aktion": "ausgabe", "ausgabe": "handy"})
	await _wait(2.0)
	_check(_modes.avatar.body.headphones.is_worn(), "Handy spielt: Kopfhörer auf")
	_phone({"aktion": "ausgabe", "ausgabe": "pc"})
	_check(await _until(_sounds, 10.0), "zurück am PC: klingt in den Kopfhörern")
	await _wait(1.5)
	await _shot("2_kopfhoerer_draussen")
	await _changes("zu Fuß")
	_phone({"aktion": "pause"})
	await _wait(2.0)
	_check(not _modes.avatar.body.headphones.is_worn(), "Musik aus: Kopfhörer ab")


## The radio standing in the own apartment: switched on, then tuned with the key.
func _at_home() -> void:
	var game := _world.get_node("InteriorGame") as InteriorGame
	var av := _modes.avatar
	game.home.go_home(av, {}, game.call(&"_nearest_id", av.global_position))
	await _until(func() -> bool: return game.home.is_inside() and not game.home.busy, 20.0)
	await _wait(2.0)
	var me := GameMessage.LOCAL_PLAYER
	var stand: Dictionary = _core.homes_state["eintraege"][me]
	var piece := {"uid": "r1", "teil": "plattenspieler_neon", "x": 0.0, "y": 0.0, "z": 0.0}
	piece.merge({"rot": 0, "farbe": "standard", "wand": "", "auf": ""})
	stand["moebel"].append(piece)
	_client.request(
		func(id: int, who: String) -> Dictionary: return HomeMessage.use_piece(id, who, me, "r1")
	)
	await _until(func() -> bool: return _place().begins_with("radio:"), 5.0)
	_check(_place().begins_with("radio:"), "Wohnungsradio an: %s" % _place())
	_check(await _until(_sounds, 10.0), "Wohnungsradio klingt")
	var before := _place()
	_press(KEY_PERIOD, false)
	await _until(func() -> bool: return _place() != before, 5.0)
	_check(_place() != before, "Punkt in der Wohnung: %s -> %s" % [before, _place()])
	await _wait(1.0)
	_check(_player.playing, "neuer Sender klingt")
	await _shot("3_wohnung_radio")


func _place() -> String:
	return str(_client.state.music.get("ort", ""))


## A change as it comes from the paired phone.
func _phone(wish: Dictionary) -> void:
	wish["vom_handy"] = true
	_client.request(
		func(id: int, me: String) -> Dictionary: return MusicMessage.change(id, me, wish)
	)


func _into_a_car() -> void:
	var drive := _world.get_node("DriveController") as DriveController
	var city := _world.get_node("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife
	await _until(func() -> bool: return not city.vehicles.vehicles.is_empty(), 20.0)
	# Next to the car first, as if walked there: the server refuses long jumps.
	_modes.put(city.vehicles.vehicles[0].driver.position() + Vector2(2.0, 0.0), 0.0, 0)
	await _wait(0.4)
	drive.start(city.vehicles.vehicles[0])
	_check(
		await _until(func() -> bool: return _client.state.music.get("ort", "") == "fahrzeug", 8.0),
		"Server weiß vom Auto"
	)


func _sounds() -> bool:
	return _player.playing and _player.get_playback_position() > 0.5


## The player plays the track the state names, and it moves on.
func _plays_the_state() -> bool:
	return _player.playing and _loaded() == str(_client.state.music.get("url", "-"))


var _loaded_url := ""


func _loaded() -> String:
	return _loaded_url


func _station() -> String:
	return str(_client.state.music.get("sender", ""))


func _track() -> String:
	return str((_client.state.music.get("laeuft", {}) as Dictionary).get("id", ""))


func _press(code: int, pad: bool) -> void:
	for down: bool in [true, false]:
		var event: InputEvent
		if pad:
			var button := InputEventJoypadButton.new()
			button.button_index = code as JoyButton
			button.pressed = down
			event = button
		else:
			var key := InputEventKey.new()
			key.physical_keycode = code as Key
			key.pressed = down
			event = key
		Input.parse_input_event(event)


func _boot() -> bool:
	for i: int in 3000:
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or not w.has_node("GameClient") or WorldLoadScreen.is_active() or i < 200:
			continue
		_world = w
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_client = w.get_node("GameClient") as GameClient
		if not _client.state.welcomed or not w.has_node("Hud/RadioPlayer"):
			continue
		_core = w.get_node("GameHost").get(&"_core")
		_radio = w.get_node("Hud/RadioPlayer")
		_player = _radio.get(&"_player")
		(_radio.get(&"_cache") as MusicCache).fetched.connect(
			func(url: String, path: String) -> void:
				if not path.is_empty():
					_loaded_url = url
		)
		if _modes.avatar == null:
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
			await _wait(2.0)
		return _modes.avatar != null
	return false


func _check(ok: bool, text: String) -> void:
	_fails += 0 if ok else 1
	print("  %s %s" % ["OK    " if ok else "FEHLER", text])


func _until(cond: Callable, seconds: float) -> bool:
	var t_end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < t_end:
		if cond.call():
			return true
		await get_tree().process_frame
	return false


func _shot(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(SHOTS % label)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout
