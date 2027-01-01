extends "res://tools/dev/sternwarte/observatory_probe_lauf.gd"
## Sequence for [code]observatory_probe.gd[/code] at the observatory of the bundled city: up the
## path from the forest, through the house, pictures of the place and frame times.

## The path from the junction in the forest to the door (world, m).
const PATH: Array[Vector2] = [
	Vector2(200, 1300),
	Vector2(201.5, 1289),
	Vector2(206.5, 1278),
	Vector2(212, 1268),
	Vector2(214, 1259),
	Vector2(214, 1250),
]
## Name -> eye and target in the frame of the house, which faces south.
const PLACE: Array[Array] = [
	["stadt_weg", Vector3(6.5, 1.2, -42), Vector3(0, 5, 0)],
	["stadt_vorplatz", Vector3(9, 3.0, -24), Vector3(0, 4.5, 0)],
	["stadt_terrasse", Vector3(8.5, 6.6, 3.0), Vector3(40, 22, 600)],
	["stadt_skyline", Vector3(13, 7, -33), Vector3(0, 16, 200)],
	["stadt_oben", Vector3(45, 38, -62), Vector3(0, 2, 0)],
	["stadt_norden", Vector3(-24, 5, 32), Vector3(0, 5, 0)],
]
const PLACE_PICTURE_S := 6.0


func _weg() -> void:
	await _outdoors()
	_put_down(PATH[0])
	await _wait(6.0)
	var low := INF
	var high := -INF
	for p: Vector2 in PATH:
		await _walk_to(Vector3(p.x, 0.0, p.y))
		await _wait(0.4)
		var at := _modes.avatar.position
		var off := Vector2(at.x, at.z).distance_to(p)
		_check(off < 0.45, "Zuweg %s, jetzt %s" % [p, at])
		low = minf(low, at.y)
		high = maxf(high, at.y)
	_check(
		low > 12.0 and high > 14.5 and high < 16.0,
		"Höhe auf dem Zuweg %.2f bis %.2f m" % [low, high]
	)
	_check(absf(_here(_xf).y) < 0.3, "vor der Tür auf Hausebene: %s" % _here(_xf))
	_ground()
	await super._weg()


## A new game begins in the own flat; who is taken out of it by hand still counts as inside and
## keeps the height of its floor.
func _outdoors() -> void:
	var game := get_tree().current_scene.get_node("InteriorGame") as InteriorGame
	var home := game.home
	# The flat opens when its house is loaded, with cold caches a minute after the world is ready.
	for i: int in 600:
		if home.is_inside() and not home.busy:
			break
		await _wait(0.2)
	home.entered.connect(func(_who: String, _key: String) -> void: _leave(home))
	if home.is_inside():
		await _leave(home)
	await _wait(1.0)
	_check(not home.is_inside(), "vor der Haustür bei %s" % _modes.avatar.position)


func _leave(home: InteriorHome) -> void:
	while home.busy:
		await get_tree().process_frame
	await home.leave(_modes.avatar, home.entrance_door(_modes.avatar.global_position))


## The ground under the whole house reaches its base and does not stand in it.
func _ground() -> void:
	var worst := 0.0
	for x: int in range(-15, 16, 3):
		for z: int in range(-8, 9, 2):
			var p := _xf * Vector3(x, 0, z)
			worst = maxf(worst, absf(DrawnGround.height_at(p.x, p.z) - _xf.origin.y))
	_check(worst < 0.05, "Boden unter dem Haus bis %.3f m daneben" % worst)


func _put_down(p: Vector2) -> void:
	_stand(Transform3D(Basis(), Vector3(p.x, DrawnGround.height_at(p.x, p.y), p.y)), Vector3.ZERO)


func _bilder() -> void:
	await _arrive(_xf, KEY)
	_modes.avatar.visible = true
	for time: String in ["nacht", "tag"]:
		await _clock(NIGHT if time == "nacht" else NOON)
		for v: Array in PLACE:
			_stand(_xf, Vector3(1.2, 0.1, -13.0))
			_look(_xf * (v[1] as Vector3), _xf * (v[2] as Vector3))
			await _wait(PLACE_PICTURE_S)
			await _picture("%s_%s" % [v[0], time])


func _zeit() -> void:
	await _arrive(_xf, KEY)
	for v: Array in PLACE:
		_look(_xf * (v[1] as Vector3), _xf * (v[2] as Vector3))
		await _wait(PLACE_PICTURE_S)
		print("  ZEIT %s %.2f ms" % [v[0], await _frame_ms()])
