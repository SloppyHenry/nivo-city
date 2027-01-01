extends "res://tools/dev/npc/nacht_haeuser_lauf.gd"
## Helpers of [code]kraftwerk_probe_lauf.gd[/code]: places, clock, keys and pictures.

const OUT := "res://.tmp/shots/kraftwerk/"
## Seconds of the clock (a day starts at 21:00, 1 h = 60 s).
const NIGHT := 150.0
const NOON := 930.0


func _site(model: String) -> Transform3D:
	var world := get_tree().current_scene
	var city := world.get_node("PixelViewport/SubViewport/Scene3D/Buildings") as CityBuildings
	for key: String in ["kw_" + model, model]:  # the city has a gate named "werkstor" of its own
		for p: GlbPlacement in city.placements:
			if p.model == key:
				return p.transform
	_check(false, model + " steht auf der Karte")
	return Transform3D.IDENTITY


func _clock(seconds: float) -> void:
	_host.server_core().clock.seconds = seconds
	await _wait(8.0)


func _stand(xf: Transform3D, at: Vector3) -> void:
	var p := xf * at
	_use.client.jump_next = true
	_modes.avatar.position.y = p.y
	_modes.avatar.place(Vector2(p.x, p.z), xf.basis.get_euler().y)
	_modes.avatar.position.y = p.y


func _here(xf: Transform3D) -> Vector3:
	return xf.affine_inverse() * _modes.avatar.position


func _room(xf: Transform3D) -> InteriorRoom:
	var s := _use.life.streamer
	for i: int in s.site_count():
		if s.site_transform(i).origin.distance_to(xf.origin) < 1.0:
			return s.room_of(i)
	return null


## In front of the first door until the room is there (rooms are only loaded near a door).
func _arrive(xf: Transform3D, key: String) -> InteriorRoom:
	var door: Dictionary = InteriorCatalog.load_file().entry(key)["tueren"][0]
	_stand(xf, (door["pos"] as Vector3) + (door["richtung"] as Vector3) * 2.0)
	return await _load_room(xf)


func _load_room(xf: Transform3D) -> InteriorRoom:
	var from := Time.get_ticks_msec()
	while _room(xf) == null and Time.get_ticks_msec() - from < 60000:
		await get_tree().process_frame
	await _wait(5.0)
	return _room(xf)


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)


func _save(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OUT + label + ".png")
