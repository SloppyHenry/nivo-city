extends "res://tools/dev/innenraum/wohnung_maengel_lauf.gd"
## Sequence for [code]wohnung_fenster.gd[/code].

const PICTURES := "res://.gyro_tmp/shots/wohnung_fenster/%s.png"
## Model -> [storey, number]; storey 0: a house entered at its street door.
const FLATS := {
	"stadtbauten/altbau_eck": [2, 1],
	"stadtbauten/gruenderzeit": [3, 2],
	"hochhaeuser/mt_wohn": [5, 1],
	"hochhaeuser/mt_loft": [4, 1],
	"hochhaeuser/wohnturm": [4, 4],
	"hochhaeuser/schlank": [4, 3],
	"wolkenkratzer/wk_glas": [5, 1],
	"altstadt/haus_erker": [0, 0],
	"haeuser/stadthaus_wohnen": [0, 0],
}


func start() -> void:
	if not await _boot():
		print("WOHNUNG FENSTER ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam.fov = 75.0
	_game.streamer.get_parent().add_child(_cam)
	for key: String in FLATS:
		var site := _nearest(func(k: String) -> bool: return k == key)
		if site < 0:
			print("Fehlt auf der Karte: ", key)
			continue
		await _visit(site, key.get_file(), FLATS[key])
	print("WOHNUNG FENSTER ERGEBNIS fertig")


func _visit(site: int, label: String, unit: Array) -> void:
	var s := _game.streamer
	var out := s.door_outward(site)
	var at := s.door_world(site) + out * 1.5
	_modes.put(Vector2(at.x, at.z), atan2(-out.x, -out.z), 1)
	await _wait(2.0)
	var d := _game.flats.house_doors.at(s.door_world(site))
	if int(unit[0]) > 0:
		d = await _hallway(site, unit)
	if d.is_empty():
		print(label, ": keine Tür")
		return
	_game.flats.enter(d, _modes.avatar)
	if not await _until(func() -> bool: return _game.flats.is_inside() and not _game.flats.busy):
		print(label, ": nicht geöffnet")
		return
	await _wait(1.5)
	var flat := s.room_of(_game.flats.site)
	var plan: Dictionary = (flat.model as InteriorFlatModel).plan
	print(label, ": ", d["adresse"], " Größe ", plan["size"], " Fenster ", plan.get("windows", []))
	await _rooms(flat, plan, label)
	var door := flat.to_global(flat.door_point())
	var rein := flat.global_basis.z.normalized()
	_modes.avatar.global_position = flat.to_global(flat.door_point() + Vector3(0, 0.3, 1.0))
	await _wait(0.5)
	_game.flats.key("F", {}, _modes.avatar)
	await _until(func() -> bool: return not _game.flats.is_inside() and not _game.flats.busy)
	_modes.put(Vector2(at.x, at.z), atan2(-out.x, -out.z), 1)
	await _wait(3.0)
	await _facade(door, rein, float(d["tiefe"]), label)


## Door of the apartment [param unit] with the figure in front of it.
func _hallway(site: int, unit: Array) -> Dictionary:
	var s := _game.streamer
	var stock := int(unit[0])
	var inside := s.door_world(site) - s.door_outward(site) * 1.5
	_modes.put(Vector2(inside.x, inside.z), 0.0, 1)
	await _until(func() -> bool: return s.room_of(site) != null)
	s.request_floor(site, stock)
	await _until(
		func() -> bool: return s.room_of(site) != null and s.room_of(site).current_floor == stock
	)
	var r := s.room_of(site)
	for c: Dictionary in FlatDoors.of(r.model, stock):
		if int(c["nr"]) == int(unit[1]):
			var spot := (c["pos"] as Vector3) - (c["rein"] as Vector3) * 0.8
			_modes.avatar.global_position = r.to_global(spot + Vector3(0, r.floor_y(stock), 0))
			await _wait(1.0)
			return _game.flats.door_at(site, _game._ids[site], _modes.avatar.global_position)
	return {}


## Every room at the back wall from its inner side, and one look across the whole flat.
func _rooms(flat: InteriorRoom, plan: Dictionary, label: String) -> void:
	var size: Vector3 = plan["size"]
	_modes.avatar.visible = false
	var n := 0
	for room: Dictionary in plan["rooms"]:
		var r: Rect2 = room["rect"]
		if r.size.x * r.size.y < 7.0:
			continue
		var y := float(plan.get("ebene", size.y)) * int(room.get("ebene", 0)) + 1.9
		var back := r.end.y > size.z - 0.5
		var eye := Vector3(r.get_center().x, y, r.position.y + 0.3 if back else r.end.y - 0.3)
		var goal := Vector3(eye.x, y - 0.35, r.end.y if back else r.position.y)
		n += 1
		await _view(flat, eye, goal, "%s_innen_%d_%s" % [label, n, str(room["name"]).left(4)])
	_modes.avatar.visible = true


## The real facade: of a flat the wall opposite its door, of a house its street side.
func _facade(door: Vector3, rein: Vector3, depth: float, label: String) -> void:
	if depth > 0.0:
		var wall := door + rein * depth + Vector3.UP * 1.4
		_place_cam(_clear(wall + Vector3.UP * 0.6, rein, 9.0), wall)
	else:
		_place_cam(_clear(door + Vector3.UP * 3.0, -rein, 15.0), door + Vector3.UP * 4.5)
	await _wait(0.6)
	await _shot("%s_aussen" % label)


## The point up to [param far] metres from [param wall] towards [param out], in front of
## whatever stands there.
func _clear(wall: Vector3, out: Vector3, far: float) -> Vector3:
	var from := wall + out * 1.8
	var query := PhysicsRayQueryParameters3D.create(from, wall + out * (far + 0.6))
	var hit := _cam.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return wall + out * far
	return (hit["position"] as Vector3) - out * 0.6


func _shot(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(PICTURES % label)
