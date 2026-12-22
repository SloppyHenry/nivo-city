extends Node
## Sequence for [code]hud_spiel.gd[/code]: the HUD in the real game with real keys.

const SHOTS_DIR := "res://.tmp/shots/hud-spiel/"

var _fails := 0
var _modes: PlayerModeSwitch
var _client: GameClient


func start() -> void:
	if not await _boot():
		print("HUD SPIEL ERGEBNIS FEHLER: Welt nicht bereit")
		return
	await _wait(2.0)
	var view := get_tree().get_first_node_in_group(HudView.GROUP) as HudView
	print(
		(
			"Angebote %s, Symbol %s, Uhr %s"
			% [view.info["offers"], view.info["sky"], view.info["clock"]]
		)
	)
	_check(
		view.info["lamp"] == not(view.info["offers"] as Array).is_empty(), "Lämpchen bei Angeboten"
	)
	_check(view.info["sky"] != &"sun" or view.info["day"], "nachts keine Sonne")
	_check(not view.info["driving"], "zu Fuß kein Akku")
	await _shot("spiel_1_lampe")
	_key(KEY_J)
	await _wait(0.5)
	_check(not view.info["lamp"], "J macht das Lämpchen aus")
	await _shot("spiel_2_auftraege")
	_key(KEY_J)
	await _wait(1.5)
	_check(not view.info["lamp"], "bleibt nach dem Schließen aus")
	print("HUD SPIEL ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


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
		if _modes != null and _modes.avatar == null and _client != null and _client.state.welcomed:
			# Start on foot where the camera is.
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
		if _modes != null and _modes.avatar != null and _client.state.welcomed:
			return true
	return false


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(SHOTS_DIR + label + ".png")


func _check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FEHLT ") + what)
	if not ok:
		_fails += 1
