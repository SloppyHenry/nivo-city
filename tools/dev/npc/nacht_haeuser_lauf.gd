extends Node
## Sequence for [code]nacht_haeuser.gd[/code].

const SHOTS := "res://.tmp/shots/nacht/"
## Second of the clock at which it is half past eleven.
const LATE := 150.0
const FRAMES := 60

var _fails := 0
var _modes: PlayerModeSwitch
var _use: NightUse
var _cam := Camera3D.new()
var _host: GameHost


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	if not await _boot():
		print("NACHT ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam.fov = 60.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_use.life.add_child(_cam)
	(get_tree().current_scene.get_node("Hud") as CanvasLayer).visible = false
	var only := Array(OS.get_cmdline_user_args())
	for v: NightVenues.Venue in _use.venues.list:
		var label := v.model.get_file()
		if v.model == PartyShip.MODEL:
			if only.size() <= 1 or "schiff" in only:
				await _ship(v)
		elif only.any(func(a: String) -> bool: return a in label) or only.size() <= 1:
			await _house(v, "%s_%d" % [label, roundi(v.at.x)])
	if only.size() <= 1 or "abend" in only:
		await _evening()
	elif "karte" in only:
		(get_tree().current_scene.get_node("Hud") as CanvasLayer).visible = true
		_modes.avatar.camera.make_current()
		await _order()
	print("NACHT ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _house(v: NightVenues.Venue, label: String) -> void:
	_host.server_core().clock.seconds = LATE
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	var front := v.xf * Vector3(0.0, 0.0, -14.0)
	_put(front, v)
	_look(v.xf * Vector3(4.5, 2.6, -12.5), v.xf * Vector3(-0.5, 2.4, 0.0))
	await _wait(3.5)
	await _shot(label + "_aussen")
	await _measure(label + " aussen")
	var any := false
	var box := AABB()
	for s: Dictionary in v.stands:
		if s["innen"]:
			var p: Vector3 = s["pos"]
			box = box.expand(p) if any else AABB(p, Vector3.ZERO)
			any = true
	if not any:
		return
	await _enter(v)
	var mid := box.get_center()
	for k: int in 2:
		# Both from the street side; the back corners are store rooms and toilets.
		var x := box.position.x if k == 0 else box.end.x
		var eye := Vector3(x, box.position.y + 2.2, box.position.z)
		_look(v.xf * eye, v.xf * Vector3(mid.x, box.position.y + 0.8, mid.z))
		await _wait(2.5)
		await _shot("%s_innen_%d" % [label, k])
	await _measure(label + " innen")
	_check(_use.life.figure_count() > 0, label + ": Leute da")


## The ship from the bank, over the pier and on both decks; walks on board on its own feet.
func _ship(v: NightVenues.Venue) -> void:
	_host.server_core().clock.seconds = LATE
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	var pier := PartyShip.piers()[0]
	_put(pier * Vector3(0.0, 0.0, 6.0), v)
	_look(pier * Vector3(14.0, 6.0, 12.0), v.xf * Vector3(0.0, 3.0, 0.0))
	await _wait(5.0)
	await _shot("schiff_ufer")
	await _measure("schiff vom Ufer")
	_look(pier * Vector3(3.0, 2.6, 8.0), pier * Vector3(0.0, 1.5, -8.0))
	await _wait(1.0)
	await _shot("schiff_gangway")
	var gate := pier.affine_inverse() * (v.xf * Vector3(2.0, 0.0, 1.75))
	for goal: Vector3 in [Vector3(0, 0, -12), Vector3(gate.x, 0, -13), gate]:
		await _walk_to(pier * goal)
	var y := _modes.avatar.position.y
	_check(absf(y - v.xf.origin.y - PartyShip.MAIN_Y) < 0.05, "an Bord, Füße auf %.2f m" % y)
	_look(v.xf * Vector3(2.6, 3.9, 12.0), v.xf * Vector3(-0.5, 2.6, 0.0))
	await _wait(2.0)
	await _shot("schiff_deck")
	await _measure("schiff Hauptdeck")
	_look(v.xf * Vector3(3.0, 7.4, 10.5), v.xf * Vector3(-0.5, 5.8, 0.0))
	await _wait(1.0)
	await _shot("schiff_oberdeck")
	_check(_use.life.figure_count() > 0, "Leute auf dem Schiff")
	for goal: Vector2 in [Vector2(0, 6.5), Vector2(-1.5, 13.6), Vector2(-2.65, 13.6)]:
		await _walk_to(v.xf * Vector3(goal.x, 0.0, goal.y))
	await _walk_to(v.xf * Vector3(-2.65, 0.0, 7.6))
	y = _modes.avatar.position.y
	_check(absf(y - v.xf.origin.y - PartyShip.UPPER_Y) < 0.05, "oben, Füße auf %.2f m" % y)
	_modes.avatar.camera.make_current()
	await _wait(0.5)
	await _shot("schiff_spieler_oben")


## Lets the figure walk to [param goal] step by step, as the keys would.
func _walk_to(goal: Vector3) -> void:
	var av := _modes.avatar
	av.set_physics_process(false)
	for k: int in 900:
		var way := Vector2(goal.x - av.position.x, goal.z - av.position.z)
		if way.length() < 0.08:
			break
		av.step(1.0 / 60.0, way.normalized(), false)
		if k % 3 == 0:
			await get_tree().process_frame
	av.set_physics_process(true)


## In front of the door until the room is there.
func _enter(v: NightVenues.Venue) -> void:
	var front := NightlifeModels.lot(v.model).position.y + float(NightlifeModels.TERRACE_M[v.model])
	_put(v.xf * Vector3(0.0, 0.0, front - 1.2), v)
	var end := Time.get_ticks_msec() + 15000
	while not _use.life.open_rooms().has(v.id) and Time.get_ticks_msec() < end:
		await _wait(0.2)
	_check(_use.life.open_rooms().has(v.id), v.id + ": Raum geladen")


## A player sits down, gets up, dances and drinks, all through the server.
func _evening() -> void:
	(get_tree().current_scene.get_node("Hud") as CanvasLayer).visible = true
	_modes.avatar.camera.make_current()
	for art: String in ["barhocker", "sofa", "tanzflaeche", "billard_stoss", "dart"]:
		_host.server_core().clock.seconds = LATE
		await _wait(1.5)
		var there := _free(art)
		for k: int in 10:
			if not there.is_empty():
				break
			_host.server_core().clock.seconds += 20.0
			await _wait(1.5)
			there = _free(art)
		if there.is_empty():
			_check(false, "freier Platz: " + art)
			continue
		var v: NightVenues.Venue = there[0]
		var i: int = there[1]
		await _enter(v)
		_put(v.spot(i) + Vector3(0.3, 0.0, 0.2), v)
		await _wait(0.4)
		_key()
		await _wait(1.5)
		_check(_use.is_seated(), "%s in %s (%s)" % [art, v.model, _use._verb])
		await _shot("spieler_" + art)
		_check(_use.escape_close(), art + ": Esc steht auf")
		await _wait(0.6)
		_check(not _use.is_seated() and _use.life.taken.is_empty(), art + ": wieder frei")
	await _order()


## At a counter: number keys order from the bar card, the figure eats or drinks at once.
func _order() -> void:
	_host.server_core().clock.seconds = LATE
	var order := get_tree().current_scene.get_node("NachtKarte") as NightOrder
	var bars: Array = order.spot.map.sites.filter(
		func(s: Dictionary) -> bool: return str(s["art"]) == "bar"
	)
	var site: Dictionary = bars[0]
	for v: NightVenues.Venue in _use.venues.list:
		if v.at.distance_to(Vector2(float(site["x"]), float(site["z"]))) < v.reach:
			await _enter(v)
			_put(Vector3(float(site["x"]), float(site["y"]), float(site["z"])), v)
	await _wait(0.6)
	_modes.avatar.yaw += PI
	_check(order.card.visible, "Karte an der Theke")
	print("  F: Karte %s, Platz %s" % [order.prompt.showing(), _use.prompt.showing()])
	_check(not (order.prompt.showing() and _use.prompt.showing()), "nur ein F-Hinweis")
	await _shot("karte")
	for k: int in order.card.goods.size():
		var cash := _use.client.state.cash
		var event := InputEventKey.new()
		event.physical_keycode = (KEY_1 + k) as Key
		event.pressed = true
		Input.parse_input_event(event)
		await _wait(1.3)
		var ware: Dictionary = order.card.goods[k]
		_check(_use.client.state.cash == cash - int(ware["preis"]), "%s bezahlt" % ware["name"])
		await _shot("karte_" + str(ware["id"]))
	# What is in the hand, seen from beside the figure.
	var core := _host.server_core()
	var me := core.record(_use.client.state.player_id)
	var av := _modes.avatar
	av.yaw += PI
	(get_tree().current_scene.get_node("Hud") as CanvasLayer).visible = false
	for ware: String in ["bier", "cocktail", "limo", "pommes", "currywurst"]:
		_host._hub.deliver(NightDesk.drinks(core, me, ware))
		var way: Vector2 = av.forward()
		var ahead := Vector3(way.x, 0.0, way.y) * 1.2 + Vector3(-way.y, 0.0, way.x) * 0.9
		_look(av.position + ahead + Vector3.UP * 1.5, av.position + Vector3.UP * 1.25)
		await _wait(1.4)
		await _shot("hand_" + ware)


func _free(art: String) -> Array:
	for v: NightVenues.Venue in _use.venues.list:
		var busy := {}
		var guests := _use.life.people(v)
		for k: int in range(0, guests.size(), 4):
			busy[int(guests[k])] = true
		for i: int in v.stands.size():
			if v.stands[i]["art"] == art and v.stands[i]["innen"] and not busy.has(i):
				return [v, i]
	return []


func _put(at: Vector3, v: NightVenues.Venue) -> void:
	_use.client.jump_next = true
	_modes.avatar.position.y = at.y
	_modes.avatar.place(Vector2(at.x, at.z), v.xf.basis.get_euler().y)


func _key() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)


## Frame time with the people and, right after, without them.
func _measure(label: String) -> void:
	var full := await _frame_ms()
	var count := _use.life.figure_count()
	_use.life.process_mode = Node.PROCESS_MODE_DISABLED
	for f: Node in _use.life.get_children():
		if f is NightFigure:
			(f as Node3D).visible = false
	var empty := await _frame_ms()
	for f: Node in _use.life.get_children():
		if f is NightFigure:
			(f as Node3D).visible = true
	_use.life.process_mode = Node.PROCESS_MODE_INHERIT
	print("  %-32s Figuren %2d, %.1f ms je Bild, ohne %.1f" % [label, count, full, empty])


func _frame_ms() -> float:
	var t := Time.get_ticks_usec()
	for i: int in FRAMES:
		await get_tree().process_frame
	return (Time.get_ticks_usec() - t) / 1000.0 / FRAMES


func _look(from: Vector3, to: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(to)
	_cam.make_current()


func _boot() -> bool:
	var end := Time.get_ticks_msec() + 240000
	var i := 0
	while Time.get_ticks_msec() < end:
		i += 1
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
		_use = w.get_node_or_null("NachtNutzen") as NightUse
		_host = w.get_node_or_null("GameHost") as GameHost
		if _modes == null or _use == null or not _use.client.state.welcomed:
			continue
		# Its stand appears in front of the figure, here in the middle of a pub.
		for n: Node in w.find_children("*", "", true, false):
			if n is FriesGame3D:
				n.process_mode = Node.PROCESS_MODE_DISABLED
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


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
