extends "res://tools/dev/npc/nacht_basis_lauf.gd"
## Sequence for [code]nacht_haeuser.gd[/code].


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	if not await _boot():
		print("NACHT ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam.fov = 60.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_use.life.add_child(_cam)
	_hud(false)
	var only := Array(OS.get_cmdline_user_args())
	for v: NightVenues.Venue in _use.venues.list:
		var label := v.model.get_file()
		if v.model == PartyShip.MODEL:
			if only.size() <= 1 or "schiff" in only:
				await _ship(v)
		elif "karte" in only or "abend" in only:
			continue
		elif only.any(func(a: String) -> bool: return a in label) or only.size() <= 1:
			await _house(v, "%s_%d" % [label, roundi(v.at.x)])
	if only.size() <= 1 or "abend" in only:
		await _evening()
	elif "karte" in only:
		_hud(true)
		_modes.avatar.camera.make_current()
		await _order()
	print("NACHT ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _house(v: NightVenues.Venue, label: String) -> void:
	_host.server_core().clock.seconds = LATE
	_host.server_core().clock.weather["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	var front := v.xf * Vector3(0.0, 0.0, -14.0)
	_put(front, v)
	# From across the street, seen from the door (the origin lies inside the large halls).
	var doors := BuildingAssets.entrances(v.model)  # none at the open beach bar
	var door: Vector3 = doors[0]["pos"] if not doors.is_empty() else Vector3.ZERO
	_look(v.xf * (door + Vector3(4.5, 2.6, -12.0)), v.xf * (door + Vector3(-0.5, 2.6, 0.0)))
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
	for piece: Node in get_tree().root.find_children("Moebel", "HouseFurniture", true, false):
		print("  %s: Möbelgruppen %d, wartend %d" % [label, piece.hung, piece.waiting()])
	await _upstairs(v, label)


## A look into every upper floor, from one corner of its stands to the middle.
func _upstairs(v: NightVenues.Venue, label: String) -> void:
	var model := _use.life.model_of(v)
	for level: int in range(1, model.stair_levels()):
		var box := AABB()
		for s: Dictionary in v.stands:
			var p: Vector3 = s["pos"]
			if s["innen"] and InteriorMesh.floor_of(p.y, model.floor_height, 9) == level:
				box = box.expand(p) if box.position != Vector3.ZERO else AABB(p, Vector3.ZERO)
		if box.position == Vector3.ZERO:
			continue
		var mid := box.get_center()
		_look(
			v.xf * (box.position + Vector3(0.0, 2.1, 0.0)),
			v.xf * Vector3(mid.x, box.position.y + 0.8, mid.z)
		)
		await _wait(2.5)
		await _shot("%s_etage_%d" % [label, level])
		await _measure("%s Etage %d" % [label, level])


## Sits on a chair upstairs and lies down on a bed above the rooftop bar.
func _rest_upstairs() -> void:
	for want: Array in [["brauhaus", "sitz"], ["rooftop_bar", "liege"], ["strandbar", "barhocker"]]:
		_host.server_core().clock.seconds = LATE
		for v: NightVenues.Venue in _use.venues.list:
			if v.model.get_file() != want[0]:
				continue
			await _enter(v)
			var i := _highest_free(v, want[1])
			_put(v.spot(i) + v.xf.basis * Vector3(0.0, 0.1, 0.0), v)
			await _wait(1.0)
			_key()
			await _wait(1.5)
			_check(_use.is_seated(), "%s in %s, Platz %d" % [want[1], v.model, i])
			await _shot("spieler_%s_%s" % want)
			_use.escape_close()
			await _wait(0.6)
			break


func _highest_free(v: NightVenues.Venue, art: String) -> int:
	var busy := {}
	var guests := _use.life.people(v)
	for k: int in range(0, guests.size(), 4):
		busy[int(guests[k])] = true
	var best := -1
	for i: int in v.stands.size():
		if str(v.stands[i]["art"]) != art or busy.has(i) or not v.stands[i]["innen"]:
			continue
		if best < 0 or v.stands[i]["pos"].y > v.stands[best]["pos"].y:
			best = i
	return best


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
	for p: Array in [[0.0, 6.5], [-1.5, 13.6], [-2.65, 13.6], [-2.65, 7.6]]:
		await _walk_to(v.xf * Vector3(p[0], 0.0, p[1]))
	y = _modes.avatar.position.y
	_check(absf(y - v.xf.origin.y - PartyShip.UPPER_Y) < 0.05, "oben, Füße auf %.2f m" % y)
	_modes.avatar.camera.make_current()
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
	_hud(true)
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
	await _rest_upstairs()
	await _order()


## At a counter: number keys order from the bar card, the figure eats or drinks at once.
func _order() -> void:
	_host.server_core().clock.seconds = LATE
	var order := get_tree().current_scene.get_node("Bestellkarte") as ShopOrder
	var is_bar := func(s: Dictionary) -> bool: return str(s["art"]) == "bar"
	var site: Dictionary = order.spot.map.sites.filter(is_bar)[0]
	for v: NightVenues.Venue in _use.venues.list:
		if v.at.distance_to(Vector2(float(site["x"]), float(site["z"]))) < v.reach:
			await _enter(v)
			_put(Vector3(float(site["x"]), float(site["y"]), float(site["z"])), v)
	await _wait(0.6)
	_modes.avatar.yaw += PI
	_check(order.card.visible, "Karte an der Theke")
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
	var av := _modes.avatar
	av.yaw += PI
	_hud(false)
	for ware: String in ["bier", "cocktail", "limo", "wasser", "pommes", "currywurst"]:
		_host._hub.deliver(NightDesk.drinks(core, core.record(_use.client.state.player_id), ware))
		var way: Vector2 = av.forward()
		var ahead := Vector3(way.x, 0.0, way.y) * 1.2 + Vector3(-way.y, 0.0, way.x) * 0.9
		_look(av.position + ahead + Vector3.UP * 1.5, av.position + Vector3.UP * 1.25)
		await _wait(1.4)
		await _shot("hand_" + ware)
