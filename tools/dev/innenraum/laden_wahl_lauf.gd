extends Node
## Sequence for [code]laden_wahl.gd[/code].

const DIR := "user://laden_wahl/"
const EYE := 1.75

var _modes: PlayerModeSwitch = null
var _game: InteriorGame = null
var _cam: Camera3D = null
var _model := "stadtbauten/gruenderzeit"


func start(args: PackedStringArray) -> void:
	var only: PackedStringArray = []
	for a: String in args:
		if a.begins_with("--nur="):
			only = a.trim_prefix("--nur=").split(",")
		if a.begins_with("--modell="):
			_model = a.trim_prefix("--modell=")
	if not await _boot():
		print("LADEN WAHL: Welt nicht bereit")
		return
	await _wait(12.0)
	_cam = Camera3D.new()
	_cam.fov = 78.0
	_cam.near = 0.05
	_modes.avatar.get_parent().add_child(_cam)  # the 3D world has its own viewport
	var refits := _refits()
	var sites := {}
	for i: int in _game.site_count():
		var key := _game.streamer.site_key(i)
		var house := InteriorGame.site_id(key, _game.streamer.site_transform(i))
		var business := str(refits.get(house, "")).get_slice("=", 1)
		if business.contains("/"):  # nothing chosen on the map: the business of the model
			business = str(HouseKind.shop_of_model(key, {}).get("geschaeft", ""))
		if key == _model and not sites.has(business):
			sites[business] = i
	print("LADEN WAHL: %s" % [sites.keys()])
	for business: String in sites:
		if only.is_empty() or only.has(business):
			await _visit(business, sites[business], args.has("--treppe"))
	print("LADEN WAHL FERTIG")


func _refits() -> Dictionary:
	for n: Node in get_tree().current_scene.find_children("*", "ShopSpot", true, false):
		return (n as ShopSpot).map.refits
	return {}


func _boot() -> bool:
	for i: int in 6000:
		await get_tree().process_frame
		var w := get_tree().current_scene
		if w == null or not w.has_node("InteriorGame") or WorldLoadScreen.is_active() or i < 300:
			continue
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_game = w.get_node("InteriorGame") as InteriorGame
		if _modes.avatar != null and _game.site_count() > 0:
			return true
		if i % 200 == 0:
			_modes.put(Vector2(0, 0), 0.0, 1)
	return false


func _visit(business: String, site: int, stairs: bool) -> void:
	var s := _game.streamer
	var xf := s.site_transform(site)
	var rooms := StoreRefit.areas(_model)
	var ground := float(StoreRules.rooms()[_model]["boden"])
	var door: Vector3 = StoreRules.door(_model)["pos"]
	var front := xf * (door + Vector3(0, 0, -5.0))
	# The same views first with the picture of the room, then with the room itself.
	var street := [Vector3(door.x - 1.5, 1.9, door.z - 12.0), door + Vector3(0, 1.6, 0)]
	var window := [door + Vector3(1.9, EYE, -3.4), door + Vector3(1.6, 1.3, 1.0)]
	var away := xf * (door + Vector3(0, 0, -48.0))
	_modes.put(Vector2(away.x, away.z), 0.0, 1)
	await _wait(2.0)
	await _until(func() -> bool: return s.room_of(site) == null)
	await _shot(xf, street[0], street[1], business + "_bild_strasse")
	await _shot(xf, window[0], window[1], business + "_bild_fenster")
	_modes.put(Vector2(front.x, front.z), 0.0, 1)
	await _wait(3.0)
	await _until(func() -> bool: return s.room_of(site) != null)
	await _wait(3.0)
	await _shot(xf, street[0], street[1], business + "_strasse")
	await _shot(xf, window[0], window[1], business + "_fenster")
	await _shot(
		xf, door + Vector3(1.2, EYE, -3.2), door + Vector3(0, 1.4, 1.0), business + "_aussen"
	)
	await _shot(xf, Vector3(2, 2.6, door.z - 13.0), Vector3(-1, 3.2, door.z), business + "_front")
	print("LADEN %s: draußen %.1f Bilder/s" % [business, await _rate()])
	var beside := xf * (door + Vector3(2.2, 0, -1.6))
	_modes.put(Vector2(beside.x, beside.z), 0.0, 1)
	await _wait(2.0)
	await _shot(
		xf, door + Vector3(-1.0, EYE, -3.0), door + Vector3(0.1, 1.2, 1.0), business + "_tuer"
	)
	var r := rooms[0]
	var mid := Vector3(r.get_center().x, ground + 0.1, r.get_center().y)
	_modes.avatar.global_position = xf * Vector3(door.x, ground + 0.1, r.position.y + 0.6)
	await _wait(4.0)
	print("LADEN %s: Raum %s Ort %s" % [business, s.room_of(site) != null, _game.place])
	_modes.avatar.global_position = xf * Vector3(r.end.x - 0.6, ground + 0.1, r.position.y + 0.7)
	var up := ground + 2.3
	var back := Vector3(mid.x, ground + 1.0, r.end.y - 1.0)
	await _shot(xf, Vector3(r.position.x + 0.3, up, r.position.y + 0.3), back, business + "_innen")
	print("LADEN %s: innen %.1f Bilder/s" % [business, await _rate()])
	back = Vector3(mid.x, ground + 1.0, r.position.y + 1.0)
	await _shot(xf, Vector3(r.position.x + 0.3, up, r.end.y - 0.3), back, business + "_links")
	await _shot(xf, Vector3(r.end.x - 0.3, up, r.end.y - 0.3), back, business + "_hinten")
	if stairs:
		await _climb(xf, site)


## The stairwell from every floor: up, down and to the outer wall.
func _climb(xf: Transform3D, site: int) -> void:
	var room := _game.streamer.room_of(site)
	for r: Dictionary in room.model.rooms():
		if str(r.get("typ", "")) != "treppenhaus" or int(r.get("etage", 0)) != 0:
			continue
		var x: Array = r["x"]
		var y: Array = r["y"]
		var at := Vector3((float(x[0]) + float(x[1])) * 0.5, 0, -(float(y[0]) + float(y[1])) * 0.5)
		for floor_nr: int in room.floors():
			var up := floor_nr * room.model.floor_height
			_modes.avatar.global_position = xf * (at + Vector3(0, up + 0.6, 0))
			await _wait(1.5)
			var eye := at + Vector3(0, up + 0.3 + EYE, 0)
			for look: Array in [["hoch", Vector3(0.4, 3, 0.6)], ["aus", Vector3(0, 0.2, 3)]]:
				await _shot(
					xf, eye, eye + (look[1] as Vector3), "treppe%d_%s" % [floor_nr, look[0]]
				)
		return


func _shot(xf: Transform3D, from: Vector3, to: Vector3, label: String) -> void:
	_cam.global_position = xf * from
	_cam.look_at(xf * to)
	_cam.make_current()
	await _wait(1.0)
	_cam.make_current()
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	if _cam.get_viewport().get_camera_3d() != _cam:
		print("LADEN %s: Bild aus %s" % [label, _cam.get_viewport().get_camera_3d().get_path()])
	get_tree().root.get_texture().get_image().save_png(DIR + label + ".png")


## Pictures per second over the next seconds.
func _rate() -> float:
	var from := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	await _wait(4.0)
	return (Engine.get_frames_drawn() - from) * 1000.0 / (Time.get_ticks_msec() - t0)


func _until(done: Callable) -> void:
	var t_end := Time.get_ticks_msec() + 15000
	while not done.call() and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
