extends "res://tools/dev/sternwarte/observatory_probe_lauf.gd"
## Sequence for [code]observatory_probe.gd[/code] at the observatory of the bundled city: up the
## path from the forest, through the house, pictures of the place and frame times.

## The path from the junction at the foot of the mountain to the door (world, m): its two ends, the
## points between them come from the map.
const FOOT := Vector2(64, 1286)
const DOOR := Vector2(214, 1292)
const PATH_NAME := "Sternwartenweg"
## The small paths: to the clearing in the south west and up the north side.
const SMALL_PATHS: Array[String] = ["Lichtungspfad", "Nordpfad"]
## The drive: how close to the door, at which speed (m/s) and for how long at most (s).
const STOP_M := 24.0
const CAR_SPEED := 7.0
const CAR_S := 150
## Name -> eye and target in the world, heights over the ground there, and maybe where the figure
## stands.
const PLACE: Array[Array] = [
	["berg_ostring", Vector3(120, 2.2, 1142), Vector3(214, 14, 1280)],
	["berg_stadt", Vector3(70, 14, 1010), Vector3(214, 14, 1280)],
	["berg_suedstrasse", Vector3(14, 2.2, 1236), Vector3(214, 5, 1280)],
	["berg_waldweg", Vector3(110, 2.0, 1191), Vector3(190, 8, 1215)],
	["berg_oben", Vector3(20, 80, 1110), Vector3(214, -10, 1275)],
	["berg_osten", Vector3(440, 70, 1190), Vector3(214, -10, 1275)],
	["berg_weg", Vector3(200, 2.6, 1211), Vector3(150, 3, 1100)],
	["berg_wald", Vector3(150, 2.2, 1221), Vector3(190, 1, 1210)],
	["berg_einstieg", Vector3(67, 2.4, 1285.5), Vector3(79, 1, 1272), Vector2(74, 1277)],
	["berg_pavillon", Vector3(159, 2.4, 1212), Vector3(149, 1.4, 1204), Vector2(153, 1207)],
	["berg_aussicht", Vector3(271, 2.4, 1237.5), Vector3(266, 2, 1205), Vector2(269.5, 1231)],
	["berg_lichtung", Vector3(124, 2.4, 1308), Vector3(124, 0.8, 1322), Vector2(125.5, 1315)],
	["berg_nordpfad", Vector3(211, 2.2, 1163), Vector3(190, 2.5, 1177)],
	["berg_waldrand", Vector3(100, 2.0, 1262), Vector3(113, 3, 1241)],
	["berg_vorplatz", Vector3(222, 2.4, 1304), Vector3(214, 5, 1280)],
	["berg_terrasse", Vector3(228, 7.0, 1289), Vector3(150, 0, 600)],
]
const PLACE_PICTURE_S := 6.0
## Around this place, so far (m), every bench and table must offer its seats.
const MOUNTAIN := Vector3(214, 0, 1280)
const MOUNTAIN_M := 165.0
const SEATS: Array[String] = ["baumbank_rund", "parkbank_klassisch", "picknicktisch"]


func _weg() -> void:
	await _outdoors()
	var path := _path()
	# The server may still put the figure back to where it left the flat.
	for i: int in 5:
		_put_down(path[0])
		await _wait(6.0)
		var at := _modes.avatar.position
		if Vector2(at.x, at.z).distance_to(path[0]) < 2.0:
			break
	var low := INF
	var high := -INF
	for p: Vector2 in path:
		await _walk_to(Vector3(p.x, 0.0, p.y))
		await _wait(0.4)
		# On a busy machine the server takes steps for too fast and puts the figure back.
		await _walk_to(Vector3(p.x, 0.0, p.y))
		await _wait(0.4)
		var at := _modes.avatar.position
		var off := Vector2(at.x, at.z).distance_to(p)
		_check(off < 0.45, "Zuweg %s, jetzt %s" % [p, at])
		low = minf(low, at.y)
		high = maxf(high, at.y)
	_check(
		low < 16.0 and high > 59.0 and high < 61.0,
		"Höhe auf dem Zuweg %.2f bis %.2f m" % [low, high]
	)
	_check(absf(_here(_xf).y) < 0.3, "vor der Tür auf Hausebene: %s" % _here(_xf))
	_ground()
	for small: String in SMALL_PATHS:
		await _small_path(small)
	await super._weg()
	await _car()


## Sits down with the use key on every bench and table of the mountain and gets up again.
func _sitzen() -> void:
	await _clock(NIGHT)
	await _outdoors()
	var seen := 0
	for v: NightVenues.Venue in _use.venues.list:
		var flat := Vector3(v.at.x, 0.0, v.at.y)
		if not v.model.get_file() in SEATS or flat.distance_to(MOUNTAIN) > MOUNTAIN_M:
			continue
		seen += 1
		_put_down(v.at)
		await _wait(5.0)
		var i := seen % v.stands.size()
		_put(v.spot(i) + v.xf.basis * Vector3(0.0, 0.1, 0.0), v)
		await _wait(1.5)
		_key()
		await _wait(1.5)
		_check(_use.is_seated(), "%s bei %s, Platz %d" % [v.model.get_file(), v.at, i])
		await _picture("sitzen_%d" % seen)
		_use.escape_close()
		await _wait(0.8)
		_check(not _use.is_seated(), "wieder aufgestanden")
	_check(seen >= 10, "Bänke und Tische am Berg: %d" % seen)
	await _standing()


## Everything planted on the mountain stands on the drawn ground.
func _standing() -> void:
	var kit: Array[GlbPlacement] = []
	kit.assign(get_tree().current_scene.find_child("Buildings", true, false).get(&"kit"))
	var seen := 0
	for p: GlbPlacement in kit:
		var at := p.transform.origin
		if Vector3(at.x, 0.0, at.z).distance_to(MOUNTAIN) > MOUNTAIN_M:
			continue
		seen += 1
		var off := at.y - DrawnGround.height_at(at.x, at.z)
		# On a slope trees are sunk in, so that the trunk does not hang over on the lower side.
		if off > 0.25 or off < (-0.65 if p.group == "baeume" else -0.25):
			_check(false, "%s (%.1f, %.1f) %.2f m daneben" % [p.model, at.x, at.z, off])
	_check(seen > 200, "Teile am Berg auf dem Boden: %d geprüft" % seen)


## On foot along the small path [param title], from its beginning to its end.
func _small_path(title: String) -> void:
	var path := _points(title)
	_put_down(path[0])
	await _wait(1.0)
	for p: Vector2 in path:
		for i: int in 2:
			await _walk_to(Vector3(p.x, 0.0, p.y))
			await _wait(0.4)
		var at := _modes.avatar.position
		_check(Vector2(at.x, at.z).distance_to(p) < 0.45, "%s %s, jetzt %s" % [title, p, at])
	_check(path.size() > 4, "%s mit %d Wegpunkten gegangen" % [title, path.size()])


## By car up the path to [constant STOP_M] before the door, steered like a player would.
func _car() -> void:
	var drive := get_tree().current_scene.find_child("DriveController", true, false)
	drive = drive if drive != null else _modes.get("_drive")
	var path: Array[Vector2] = _path().slice(1)
	var from: Vector2 = path[0]
	var car := (drive as DriveController).build_car(
		Color.ORANGE, VehicleModels.PLAYER_TYPE, from, _heading(from, path[1])
	)
	car.set_physics_process(false)
	var goal := 1
	var gap := 0.0
	var aside := 0.0
	for i: int in 60 * CAR_S:
		await get_tree().physics_frame
		var at := Vector2(car.position.x, car.position.z)
		while goal < path.size() - 1 and at.distance_to(path[goal]) < 7.0:
			goal += 1
		if at.distance_to(DOOR) < STOP_M:
			break
		var turn := wrapf(_heading(at, path[goal]) - car.physics.yaw, -PI, PI)
		var slow := 1.0 if car.physics.speed < CAR_SPEED else 0.0
		car.drive(1.0 / 60.0, slow, clampf(-turn * 3.0, -1.0, 1.0), false)
		gap = maxf(gap, absf(car.position.y - DrawnGround.height_at(at.x, at.y)))
		aside = maxf(aside, _aside(at, path))
	var end := car.position
	_check(Vector2(end.x, end.z).distance_to(DOOR) < STOP_M, "Auto oben, jetzt %s" % end)
	_check(gap < 0.6 and aside < 4.0, "Auto %.2f m über Grund, %.1f m neben dem Weg" % [gap, aside])
	car.queue_free()


## Distance of [param at] from the nearest stretch of [param path].
static func _aside(at: Vector2, path: Array[Vector2]) -> float:
	var out := INF
	for i: int in range(1, path.size()):
		var near := Geometry2D.get_closest_point_to_segment(at, path[i - 1], path[i])
		out = minf(out, at.distance_to(near))
	return out


static func _heading(from: Vector2, to: Vector2) -> float:
	return atan2(to.x - from.x, to.y - from.y)


## Every other point of the path on the map from the junction to the door.
static func _path() -> Array[Vector2]:
	var out: Array[Vector2] = [FOOT]
	out.append_array(_points(PATH_NAME))
	out.append(DOOR)
	return out


## Every other point of the path [param title] on the map.
static func _points(title: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var file := FileAccess.get_file_as_string(MapSource.NEONTAL_DIR.path_join("karte.json"))
	for s: Dictionary in (JSON.parse_string(file) as Dictionary)["segmente"]:
		if s["name"] == title:
			var points: Array = s["points"]
			for i: int in range(1, points.size(), 2):
				out.append(Vector2(points[i][0], points[i][1]))
	return out


## [param p] lifted onto the ground there.
static func _on_ground(p: Vector3) -> Vector3:
	return p + Vector3.UP * DrawnGround.height_at(p.x, p.z)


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
			if v.size() > 3:
				_put_down(v[3] as Vector2)
			else:
				_stand(_xf, Vector3(1.2, 0.1, -13.0))
			_look(_on_ground(v[1] as Vector3), _on_ground(v[2] as Vector3))
			await _wait(PLACE_PICTURE_S)
			await _picture("%s_%s" % [v[0], time])


func _zeit() -> void:
	await _arrive(_xf, KEY)
	for v: Array in PLACE:
		_look(_on_ground(v[1] as Vector3), _on_ground(v[2] as Vector3))
		await _wait(PLACE_PICTURE_S)
		print("  ZEIT %s %.2f ms" % [v[0], await _frame_ms()])
