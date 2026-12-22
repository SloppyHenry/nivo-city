extends "res://tools/dev/innenraum/wohnung_maengel_lauf.gd"
## Sequence for [code]raum_massstab.gd[/code].

const PICTURES := "res://.gyro_tmp/shots/raum_massstab/%s.png"
## Small and large home.
const HOMES: Array[String] = ["hochhaeuser/", "haeuser/"]
## Towers with hallways: stair door (local x, z) and floor shown.
const TOWERS := {
	"hochhaeuser/hotel_neon": [Vector2(-1.75, 1.125), 3],
	"bahnhofsviertel/hotel_komet": [Vector2(-1.75, 0.125), 3],
}


func start() -> void:
	if not await _boot():
		print("RAUM MASSSTAB ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam.fov = 70.0
	_game.streamer.get_parent().add_child(_cam)
	for group: String in HOMES:
		await _home(group)
	for key: String in TOWERS:
		await _tower(key)
	print("RAUM MASSSTAB ERGEBNIS fertig")


func _home(group: String) -> void:
	var site := _nearest(func(key: String) -> bool: return key.begins_with(group))
	var home := _game.home
	var s := _game.streamer
	var at := s.door_world(site) + s.door_outward(site) * 1.5
	_modes.put(Vector2(at.x, at.z), 0.0, 1)
	await _wait(0.3)
	_game.enter_saved({"gebaeude": "wohnung:", "stock": 0, "haus": _game._ids[site]})
	if not await _until(func() -> bool: return home.is_inside() and not home.busy):
		print("Wohnung ", _game._ids[site], ": nicht geöffnet")
		return
	await _wait(1.5)
	var r := home.room()
	print("Wohnung ", home.model_key, " Box ", r.model.bounds.size)
	await _inside(r, r.door_point(), -r.door_outward(), "heim_" + home.model_key.get_file())
	_modes.avatar.global_position = r.to_global(r.door_point() - r.door_outward() * 0.8)
	home.leave(_modes.avatar, home.entrance_door(_modes.avatar.global_position))
	await _until(func() -> bool: return not home.is_inside() and not home.busy)


## Looks into the room from the door, across it, and through the player's own camera.
func _inside(r: InteriorRoom, door: Vector3, rein: Vector3, label: String) -> void:
	var floor_at := Vector3(door.x, 0.0, door.z)
	var av := _modes.avatar
	var side := signf(-door.x) if not r.model is InteriorFlatModel else 0.0
	_place_cam(
		r.to_global(floor_at + rein * 0.5 + Vector3.UP * 1.9),
		r.to_global(floor_at + rein * 5.5 + Vector3(side * 1.5, 1.2, 0.0))
	)
	await _wait(0.4)
	await _shot(label + "_1_tuer")
	var spot := r.to_global(floor_at + rein * 2.6)
	av.global_position = Vector3(spot.x, av.global_position.y, spot.z)
	var dir := (r.global_basis * rein).normalized()
	for turn: Array in [[0.0, "_2_spieler"], [PI, "_3_spieler_zurueck"]]:
		av.camera.yaw = atan2(dir.x, dir.z) + float(turn[0])
		av.rotation.y = av.camera.yaw
		av.camera.make_current()
		await _wait(2.5)
		await _shot(label + str(turn[1]))
		var pivot := av.global_position + Vector3.UP * OrbitCamera.PIVOT_HEIGHT
		var gap := av.camera.global_position.distance_to(pivot)
		print("Raum %s%s: Kamera %.2f m hinter der Figur" % [label, turn[1], gap])


func _tower(key: String) -> void:
	var site := _nearest(func(k: String) -> bool: return k == key)
	if site < 0:
		print("Turm fehlt ", key)
		return
	var label := key.get_file()
	var s := _game.streamer
	var from := s.door_world(site) - s.door_outward(site) * 3.0
	_modes.put(Vector2(from.x, from.z), 0.0, 1)
	if not await _until(func() -> bool: return s.room_of(site) != null):
		print("Turm lädt nicht ", key)
		return
	await _wait(1.0)
	var xz: Vector2 = TOWERS[key][0]
	var stair := Vector3(xz.x, 0.3, xz.y)
	await _stairs(s.room_of(site), stair, label + "_eg")
	var stock := int(TOWERS[key][1])
	s.request_floor(site, stock)
	await _until(func() -> bool: return s.room_of(site).current_floor == stock)
	var r := s.room_of(site)
	stair.y = r.floor_y(stock)
	_modes.avatar.global_position = r.to_global(stair + Vector3(4.0, 0.0, -0.8))
	await _wait(1.0)
	await _stairs(r, stair, label + "_flur")
	await _view(
		r, stair + Vector3(6.5, 1.6, -0.8), stair + Vector3(-2.0, 1.2, -0.8), label + "_flur_laengs"
	)
	await _flat(site, r, stock, label)


## A stair door from the hallway: far (figure away) and with the figure in front of it.
func _stairs(r: InteriorRoom, stair: Vector3, label: String) -> void:
	var away := stair + Vector3(3.6, 0.0, -0.8)
	_modes.avatar.global_position = r.to_global(away)
	await _wait(0.8)
	await _view(
		r, stair + Vector3(2.5, 1.6, -1.35), stair + Vector3(-0.1, 1.15, 0), label + "_treppentuer"
	)
	_modes.avatar.global_position = r.to_global(stair + Vector3(0.0, 0.0, -0.7))
	await _wait(0.8)
	await _view(
		r,
		stair + Vector3(2.5, 1.6, -1.35),
		stair + Vector3(-0.1, 1.15, 0),
		label + "_treppentuer_nah"
	)


## First flat of the floor, seen from the hallway and inside.
func _flat(site: int, r: InteriorRoom, stock: int, label: String) -> void:
	var doors := FlatDoors.of(r.model, stock)
	if doors.is_empty():
		return
	var pos: Vector3 = doors[0]["pos"] + Vector3(0, r.floor_y(stock), 0)
	_modes.avatar.global_position = r.to_global(pos)
	await _wait(1.0)
	var d := _game.flats.door_at(site, _game._ids[site], r.to_global(pos))
	print("Wohnungstür ", d.get("adresse", "keine"), " ", pos)
	if d.is_empty():
		return
	var rein: Vector3 = d["rein"]
	await _view(
		r,
		pos - rein * 1.1 + Vector3(2.2, 1.6, 0),
		pos + rein * 0.7 + Vector3.UP * 1.1,
		label + "_wohnungstuer"
	)
	_game.flats.enter(d, _modes.avatar)
	if not await _until(func() -> bool: return _game.flats.is_inside() and not _game.flats.busy):
		return
	await _wait(1.0)
	var flat := _game.flats.room()
	print("Kaufwohnung ", d["adresse"], " Box ", flat.model.bounds.size)
	await _inside(flat, flat.door_point(), -flat.door_outward(), label + "_kauf")
	_game.flats.leave(_modes.avatar)
	await _until(func() -> bool: return not _game.flats.is_inside() and not _game.flats.busy)


func _shot(label: String) -> void:
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	# A covered window or a busy machine skips drawing and would hand out an old picture.
	RenderingServer.force_draw()
	get_tree().root.get_texture().get_image().save_png(PICTURES % label)
