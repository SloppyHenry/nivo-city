extends Node
## Sequence for [code]navi_spiel.gd[/code]: real figure, real keys and mouse clicks.

## Road distance of the goal (m), so the walk stays short.
const GOAL_MIN := 180.0
const GOAL_MAX := 320.0

var _fails := 0
var _modes: PlayerModeSwitch
var _client: GameClient
var _mini: Minimap
var _big: NaviMap
var _net: MobilNet


func start() -> void:
	if not await _boot():
		print("NAVI SPIEL ERGEBNIS FEHLER: Welt nicht bereit")
		return
	await _wait(2.0)
	_check(_mini.visible, "Minimap ist ohne Route sichtbar")
	_check(_mini.city.streets.size() > 50, "Minimap hat Straßen (%d)" % _mini.city.streets.size())
	_check(_client.state.navi.is_empty(), "keine Route beim Start")
	await _shot("1_minimap_ohne_route")
	# Big map with M.
	_key(KEY_M)
	await _wait(0.5)
	_check(_big.visible, "M öffnet die große Karte")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Maus ist frei bei offener Karte")
	await _shot("2_karte_m")
	await _use_map()
	var goal := _pick_goal()
	_check(goal != Vector2.INF, "Ziel auf der Straße gefunden")
	if goal == Vector2.INF:
		return _end()
	var px := await _centre_on(goal)
	await _click(px)
	await _wait(1.0)
	var navi := _client.state.navi
	_check(navi.has("punkte"), "Klick auf die Karte setzt ein Ziel")
	if not navi.has("punkte"):
		print("  Server: ", _big._note)
		return _end()
	var landed := Vector2(float(navi["ziel"]["x"]), float(navi["ziel"]["z"]))
	_check(
		landed.distance_to(goal) < 3.0,
		"Ziel liegt am geklickten Punkt (%.1f m)" % landed.distance_to(goal)
	)
	_check(int(navi.get("sekunden", 0)) > 0, "Ankunftszeit da (%s s)" % navi.get("sekunden"))
	_check((navi.get("schritte", []) as Array).size() >= 1, "Schritte da: %s" % _arten(navi))
	await _shot("3_karte_mit_route")
	_key(KEY_M)
	await _wait(0.5)
	_check(not _big.visible, "M schließt die Karte")
	await _wait(0.5)
	_check(
		not _mini.step.is_empty(),
		"Minimap zeigt nächsten Schritt: %s" % Minimap.step_text(_mini.step)
	)
	# Leave the route sideways: the server routes anew.
	var before := int(_client.state.navi.get("meter", 0))
	await _detour()
	await _wait(4.0)
	var after := _client.state.navi
	_check(after.has("punkte"), "Route bleibt nach Abweichung")
	print("  Meter vorher %d, nachher %s" % [before, after.get("meter")])
	await _shot("5_nach_abweichung")
	# Walk the route to the end.
	var arrived := await _walk_route()
	_check(arrived, "Ankunft erkannt, Route gelöscht")
	await _shot("6_angekommen")
	# Delete clears a new route.
	_key(KEY_M)
	await _wait(0.3)
	await _click(await _centre_on(_pick_goal()))
	await _wait(1.0)
	var has := not _client.state.navi.is_empty()
	_key(KEY_DELETE)
	await _wait(1.0)
	_check(has and _client.state.navi.is_empty(), "Entf löscht die Route")
	_key(KEY_ESCAPE)
	await _wait(0.3)
	_check(not _big.visible, "Esc schließt die Karte")
	_end()


## Whole city first, then the filter, a place under the pointer, wheel, Z and the gamepad.
func _use_map() -> void:
	var city := _mini.city
	var a := _big.world_at(Vector2.ZERO)
	var shown := Rect2(a, _big.world_at(_big.size) - a)
	_check(shown.encloses(city.bounds), "Karte öffnet mit der ganzen Stadt")
	var first := MapPins.kinds_of(city)[0]
	_key(KEY_1)
	await _wait(0.2)
	_check(MapPins.hidden.get(first, false), "Taste 1 blendet %s aus" % first)
	_key(KEY_1)
	var pins := MapPins.groups(city.places, minf(_big.size.x, _big.size.y) / 400.0, true)
	var near: Array[Dictionary] = []
	for pin: Dictionary in pins:
		if pin["count"] == 1 and not _net.route(_modes.spot(), pin["at"]).is_empty():
			near.append(pin["place"])
	await _click(await _centre_on(near[0]["at"]))
	await _wait(1.0)
	var target := str((_client.state.navi.get("ziel", {}) as Dictionary).get("name", ""))
	_check(target == MapPins.title(near[0]), "Klick auf ein Symbol: Ziel heißt %s" % target)
	_key(KEY_DELETE)
	await _wait(0.5)
	await _use_pad()
	_key(KEY_Z)
	await _wait(1.0)
	_check(_big.view.distance_to(_mini.center) < 1.0, "Z zeigt die Figur")


## Moves the map to [param at]; its pixel in the window.
func _centre_on(at: Vector2) -> Vector2:
	_big._followed = false
	_big.view = at
	_big.range_m = 200.0
	_big.settle()
	await _wait(0.3)
	return _pixel_of(at)


func _use_pad() -> void:
	_pad(JOY_BUTTON_LEFT_STICK)
	await _wait(1.0)
	_check(_client.state.navi.has("punkte"), "L3 setzt das Ziel im Kreuz")
	await _shot("2_karte_gamepad")
	_pad(JOY_BUTTON_X)
	await _wait(1.0)
	_check(_client.state.navi.is_empty(), "X löscht das Ziel")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	await _wait(0.2)
	_check(MapPins.hidden.values().count(true) == 2, "Steuerkreuz rechts blendet aus")
	_pad(JOY_BUTTON_DPAD_RIGHT)


func _pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _end() -> void:
	print("NAVI SPIEL ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _boot() -> bool:
	var t_end := Time.get_ticks_msec() + 240000
	var i := 0
	while Time.get_ticks_msec() < t_end:
		i += 1
		await get_tree().process_frame
		if i % 600 == 0:
			print("warte: ", [_modes, _client, _mini, _big, _net])
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
		_client = w.get_node_or_null("GameClient") as GameClient
		_mini = w.get_node_or_null("Hud/Minimap") as Minimap
		_big = w.get_node_or_null("Hud/NaviMap") as NaviMap
		var view := w.get_node_or_null("PixelViewport/SubViewport/Scene3D/MobilView") as MobilView
		_net = null if view == null else view.net
		if _modes != null and _modes.avatar == null and _client != null and _client.state.welcomed:
			# Start on foot where the camera is.
			_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
		if _modes != null and _modes.avatar != null and _client.state.welcomed and _mini != null:
			return _big != null and _net != null
	return false


## A graph point GOAL_MIN..GOAL_MAX m along the roads from the player.
func _pick_goal() -> Vector2:
	var me := _modes.spot()
	var best := Vector2.INF
	for s: Dictionary in _net.plan()["strassen"]:
		if int(s["k"]) > StreetGraph.Class.GRID:
			continue
		for q: Array in s["p"]:
			var p := Vector2(float(q[0]), float(q[1]))
			if p.distance_to(me) > GOAL_MAX * 0.8:
				continue
			var way := _net.route(me, p)
			if way.is_empty():
				continue
			var m := float(way["meter"])
			if m >= GOAL_MIN and m <= GOAL_MAX:
				return p
	return best


func _pixel_of(world: Vector2) -> Vector2:
	var scale := minf(_big.size.x, _big.size.y) * 0.5 / _big.range_m
	var local := _big.size * 0.5 + Minimap.to_map(world, _big.view, NaviMap.NORTH, scale)
	# Canvas to window pixels (the window is stretched).
	return _big.get_viewport().get_final_transform() * (_big.get_global_rect().position + local)


func _click(at: Vector2) -> void:
	Input.warp_mouse(at)
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _detour() -> void:
	var pts: Array = _client.state.navi["punkte"]
	var a := Vector2(float(pts[0][0]), float(pts[0][1]))
	var b := Vector2(float(pts[1][0]), float(pts[1][1]))
	var side := (b - a).normalized().orthogonal() * 45.0
	await _go(_modes.spot() + side, 15.0)


## Walks the route points in order; follows a new route if the server sends one. True once
## the server reports the arrival.
func _walk_route() -> bool:
	var t_end := Time.get_ticks_msec() + 150000
	var walking: Array = []
	var idx := 0
	while Time.get_ticks_msec() < t_end:
		var navi := _client.state.navi
		if navi.is_empty():
			return true
		var pts: Array = navi["punkte"]
		if pts != walking:
			walking = pts
			idx = 0
		while idx < pts.size() - 1:
			var p := Vector2(float(pts[idx][0]), float(pts[idx][1]))
			if p.distance_to(_modes.spot()) > 3.0:
				break
			idx += 1
		await _go(Vector2(float(pts[idx][0]), float(pts[idx][1])), 2.0)
	var me := _modes.spot()
	print(
		"  Lauf endet bei %s, Route %s" % [me.snapped(Vector2.ONE), _client.state.navi.get("meter")]
	)
	return false


func _go(goal: Vector2, max_s: float) -> void:
	var t_end := Time.get_ticks_msec() + int(max_s * 1000.0)
	var av := _modes.avatar
	while Time.get_ticks_msec() < t_end:
		var d := goal - _modes.spot()
		if d.length() < 1.5:
			break
		av.camera.yaw = atan2(d.x, d.y)
		Input.action_press("move_forward")
		Input.action_press("avatar_run")
		await get_tree().physics_frame
	Input.action_release("move_forward")
	Input.action_release("avatar_run")


func _arten(navi: Dictionary) -> String:
	var out: Array[String] = []
	for s: Dictionary in navi.get("schritte", []):
		out.append("%s@%s" % [s["art"], s["bei_m"]])
	return ", ".join(out)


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


const SHOTS_DIR := "user://navi_spiel/"
