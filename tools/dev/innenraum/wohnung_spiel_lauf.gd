extends Node
## Sequence for [code]wohnung_spiel.gd[/code].

const MODELS: Array[String] = ["hochhaeuser/mt_wohn", "broadway/insel_trapez_m"]
const FLOOR := 5

var _modes: PlayerModeSwitch = null
var _game: InteriorGame = null


func start() -> void:
	if not await _boot():
		print("WOHNUNG SPIEL ERGEBNIS FEHLER: Welt nicht bereit")
		return
	var models := MODELS.duplicate()
	models[1] = _generated_tower()
	for model: String in models:
		var site := _site_of(model)
		if site < 0:
			print("kein Gebäude ", model)
			continue
		await _visit(site, model.get_file())
	await _visit_house()
	print("WOHNUNG SPIEL ERGEBNIS fertig")


## A house bought whole: to its street door, in, upstairs view, out.
func _visit_house() -> void:
	print("Häuser zum Kaufen: ", _game.flats.house_doors.size())
	var d: Dictionary = {}
	for i: int in _game.site_count():
		var key := _game.streamer.site_key(i)
		if FlatDoors.house_levels(key) >= 2:
			d = _game.flats.house_doors.at(_game.streamer.door_world(i))
			if not d.is_empty() and FlatInfo.can_enter(_game.flats.info_of(d["adresse"])):
				break
	if d.is_empty():
		print("kein Haus")
		return
	var av := _modes.avatar
	var at: Vector3 = d["welt"]
	var rein: Vector3 = d["welt_rein"]
	_modes.put(Vector2(at.x - rein.x * 1.2, at.z - rein.z * 1.2), atan2(-rein.x, -rein.z), 1)
	await _wait(2.0)
	_face(atan2(rein.x, rein.z))
	await _wait(0.5)
	var here := _game.flats.door_at(-1, "", av.position)
	print(
		"Haus: ",
		here.get("adresse", "-"),
		" ",
		_game.flats.hint(here) if not here.is_empty() else []
	)
	await _shot("haus_1_tuer")
	if here.is_empty():
		return
	_game.flats.key("F", here, av)
	await _until(func() -> bool: return _game.flats.is_inside() and not _game.flats.busy)
	await _wait(1.5)
	await _shot("haus_2_innen")
	_face(atan2(-rein.x, -rein.z))
	await _wait(0.8)
	await _shot("haus_2b_zur_tuer")
	var flat := _game.streamer.room_of(_game.flats.site)
	var plan: Dictionary = (flat.model as InteriorFlatModel).plan
	var size: Vector3 = plan["size"]
	print("Haus: ", plan["etagen"], " Etagen, ", plan["rooms"].size(), " Räume, Größe ", size)
	var hall: Rect2 = plan["rooms"][0]["rect"]
	var x := 0.2 + 0.5
	av.position = flat.to_global(Vector3(x, 0.3, hall.position.y - 0.7))
	await _wait(0.5)
	await _go(flat.to_global(Vector3(x, 0.0, hall.end.y + 1.0)))
	print("Haus Treppe: Figur y ", snappedf(av.position.y - flat.global_position.y, 0.01))
	await _go(flat.to_global(Vector3(size.x * 0.5, 0.0, size.z - 1.8)))
	await _wait(0.5)
	var window := flat.global_basis.z
	_face(atan2(window.x, window.z))
	await _wait(1.0)
	await _shot("haus_3_oben")
	await _measure("Haus oben", flat)
	print("Haus oben: Figur y ", snappedf(av.position.y - flat.global_position.y, 0.01))
	av.position = flat.to_global(flat.door_point() + Vector3(0, 0.3, 1.0))
	await _wait(0.5)
	_game.flats.key("F", {}, av)
	await _until(func() -> bool: return not _game.flats.is_inside() and not _game.flats.busy)
	await _wait(1.0)
	await _shot("haus_4_draussen")
	print("Haus: draußen ", av.position.snapped(Vector3.ONE * 0.1))


func _visit(site: int, label: String) -> void:
	var s := _game.streamer
	var door := s.door_world(site)
	_modes.put(Vector2(door.x, door.z), 0.0, 1)
	await _wait(1.5)
	var av := _modes.avatar
	s.request_floor(site, FLOOR)
	if not await _until(
		func() -> bool: return s.room_of(site) != null and s.room_of(site).current_floor == FLOOR
	):
		print(label, ": Etage nicht geladen")
		return
	var r := s.room_of(site)
	var doors := FlatDoors.of(r.model, FLOOR)
	print(label, ": ", doors.size(), " Wohnungstüren auf Etage ", FLOOR)
	if doors.is_empty():
		return
	var d: Dictionary = doors[0]
	for c: Dictionary in doors:
		var adr := FlatDoors.address(_game._ids[site], FLOOR, int(c["nr"]))
		if FlatInfo.can_enter(_game.flats.info_of(adr)):
			d = c
			break
	var at := r.to_global((d["pos"] as Vector3) + Vector3(0, r.floor_y(FLOOR), 0))
	var rein := (r.global_basis * (d["rein"] as Vector3)).normalized()
	av.position = at - rein * 1.4
	_face(atan2(rein.x, rein.z))
	await _wait(1.0)
	var here := _game.flats.door_at(site, _game._ids[site], av.position)
	print(
		label,
		": Tür ",
		here.get("adresse", "-"),
		" Hinweis ",
		_game.flats.hint(here) if not here.is_empty() else []
	)
	await _shot(label + "_1_flur")
	if here.is_empty():
		return
	_game.flats.key("F", here, av)
	await _until(func() -> bool: return _game.flats.is_inside() and not _game.flats.busy)
	await _wait(1.5)
	await _shot(label + "_2_innen")
	_face(atan2(-rein.x, -rein.z))
	await _wait(0.8)
	await _shot(label + "_2b_zur_tuer")
	var flat := s.room_of(_game.flats.site)
	var size: Vector3 = (flat.model as InteriorFlatModel).plan["size"]
	av.position = flat.to_global(Vector3(size.x * 0.5, 0.3, size.z - 1.6))
	var window := flat.global_basis.z
	_face(atan2(window.x, window.z))
	await _wait(1.0)
	await _shot(label + "_3_fenster")
	await _measure(label + " Fenster", flat)
	print(
		label,
		": Wohnung ",
		(flat.model as InteriorFlatModel).plan["rooms"].size(),
		" Räume, Größe ",
		size
	)
	av.position = flat.to_global(flat.door_point() + Vector3(0, 0.3, 1.0))
	await _wait(0.5)
	_game.flats.key("F", {}, av)
	await _until(func() -> bool: return not _game.flats.is_inside() and not _game.flats.busy)
	await _wait(1.0)
	await _shot(label + "_4_zurueck")
	print(label, ": zurück, Ort ", _game.place)


func _boot() -> bool:
	for i: int in 3000:
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or not w.has_node("InteriorGame") or WorldLoadScreen.is_active() or i < 200:
			continue
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_game = w.get_node("InteriorGame") as InteriorGame
		if _site_of(MODELS[0]) >= 0:
			return true
	return false


## A generated building on the map with at least six floors.
func _generated_tower() -> String:
	var cat := _game.streamer.loader.catalog
	for i: int in _game.site_count():
		var e := cat.entry(_game.streamer.site_key(i))
		if bool(e.get("erzeugt", false)) and int(e.get("etagen", 1)) > FLOOR:
			return _game.streamer.site_key(i)
	return ""


func _site_of(model: String) -> int:
	for i: int in _game.site_count():
		if _game.streamer.site_key(i) == model:
			return i
	return -1


func _go(goal: Vector3) -> void:
	var t_end := Time.get_ticks_msec() + 15000
	var av := _modes.avatar
	while Time.get_ticks_msec() < t_end:
		var d := goal - av.position
		if Vector2(d.x, d.z).length() < 0.35:
			break
		av.camera.yaw = atan2(d.x, d.z)
		Input.action_press("move_forward")
		await get_tree().physics_frame
	Input.action_release("move_forward")


## Frame times at the current view: with all lights of [param room], then without them.
func _measure(label: String, room: Node) -> void:
	var lights := room.find_children("*", "OmniLight3D", true, false)
	var with := await _frames(2.0)
	for l: Node in lights:
		(l as Light3D).visible = false
	var without := await _frames(2.0)
	for l: Node in lights:
		(l as Light3D).visible = true
	print(
		"MESSUNG %s: %d Lichter, %.1f ms mit, %.1f ms ohne" % [label, lights.size(), with, without]
	)


func _frames(sec: float) -> float:
	var t0 := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() - t0 < sec * 1000000.0:
		await get_tree().process_frame
		n += 1
	return (Time.get_ticks_usec() - t0) / 1000.0 / maxi(n, 1)


func _face(yaw: float) -> void:
	InteriorHome._face(_modes.avatar, yaw)


func _until(cond: Callable) -> bool:
	var t_end := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < t_end:
		if cond.call():
			return true
		await get_tree().process_frame
	return false


func _shot(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png("user://wohnung_spiel/%s.png" % label)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout
