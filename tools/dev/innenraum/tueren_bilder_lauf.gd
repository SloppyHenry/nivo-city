extends "res://tools/dev/innenraum/raum_massstab_lauf.gd"
## Sequence for [code]tueren_bilder.gd[/code].

const TARGET := "res://.gyro_tmp/shots/tueren_bilder/%s.png"
const HOTEL := "bahnhofsviertel/hotel_komet"
const POST := "oeffentlich/post"


func start() -> void:
	if not await _boot():
		print("TUEREN BILDER ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_cam.fov = 70.0
	_game.streamer.get_parent().add_child(_cam)
	var only := OS.get_cmdline_user_args().slice(1)
	if only.is_empty() or only.has("hotel"):
		await _tower(HOTEL)
		await _elevator(HOTEL)
	for key: String in only:
		if key.contains("/"):
			await _elevator(key)
	if only.is_empty() or only.has("post"):
		await _post()
	if only.is_empty() or only.has("heim"):
		for group: String in HOMES:
			await _home(group)
	print("TUEREN BILDER ERGEBNIS fertig")


## The room of the nearest building [param key] with the figure at its street door.
func _enter(key: String) -> InteriorRoom:
	var site := _nearest(func(k: String) -> bool: return k == key)
	if site < 0:
		print("fehlt ", key)
		return null
	var s := _game.streamer
	var from := s.door_world(site) - s.door_outward(site) * 2.0
	_modes.put(Vector2(from.x, from.z), 0.0, 1)
	if not await _until(func() -> bool: return s.room_of(site) != null):
		print("lädt nicht ", key)
		return null
	s.request_floor(site, 0)
	await _wait(1.0)
	return s.room_of(site)


## Elevator from the hallway (shut), open, from inside, and an upper floor.
func _elevator(key: String) -> void:
	var r := await _enter(key)
	if r == null:
		return
	if r.lift_count() == 0:
		print("kein Aufzug ", key)
		return
	var label := key.get_file()
	var out := r.model.lift_facing[0]
	var side := out.cross(Vector3.UP)
	var at := r.lift_point(0)
	at.y = r.floor_y(0)
	_modes.avatar.global_position = r.to_global(at + out * 4.5)
	await _wait(0.8)
	var eye := at + out * 3.2 + side * 0.4 + Vector3.UP * 1.6
	await _view(r, eye, at + Vector3.UP * 1.3, label + "_aufzug_1_zu")
	_modes.avatar.global_position = r.to_global(at + out * 1.7 + side * 0.9)
	await _wait(1.0)
	await _view(r, eye, at + Vector3.UP * 1.3, label + "_aufzug_2_offen")
	await _view(
		r,
		at + out * 0.6 - side * 0.3 + Vector3.UP * 1.6,
		at - out + side,
		label + "_aufzug_3_kabine"
	)


## Post office: counter hall, the new corridor and the stair door behind it.
func _post() -> void:
	var r := await _enter(POST)
	if r == null:
		return
	for leaf: Node in r.find_children("*", "InteriorLeaf", true, false):
		print("Post Tür ", leaf.name, " ", (leaf as Node3D).position)
	var y := r.floor_y(0)
	var av := _modes.avatar
	av.global_position = r.to_global(Vector3(-7.0, y, 2.0))
	await _wait(0.6)
	await _view(r, Vector3(-4.0, y + 2.0, -4.6), Vector3(-6.0, y + 0.9, 3.0), "post_1_halle")
	av.global_position = r.to_global(Vector3(-2.0, y, -3.5))
	await _wait(0.9)
	await _view(r, Vector3(-5.5, y + 1.7, -3.2), Vector3(-1.0, y + 1.2, -3.5), "post_2_tuer")
	await _view(r, Vector3(2.7, y + 1.7, -4.2), Vector3(-2.0, y + 1.2, -2.6), "post_3_flur")
	await _view(r, Vector3(-2.5, y + 1.7, -4.2), Vector3(2.0, y + 1.2, -2.6), "post_4_aufzug")


func _shot(label: String) -> void:
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	RenderingServer.force_draw()
	get_tree().root.get_texture().get_image().save_png(TARGET % label)
