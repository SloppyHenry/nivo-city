extends "res://tools/dev/ubahn/metro_ride.gd"
## Pictures of one station and of a train at fixed places, to compare before and after a change.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/ubahn/metro_look.gd bilder \
##       karte=res://.tmp/karte.json [halt=Friesenplatz] [wetter=schnee] [vorschau] [zug] [tag=neu]
## `karte=` is a whole map file (else the small test map), `vorschau` goes through the editor and
## its preview, `zug` waits for a train and looks around inside. Untyped (--script).

const DIR := "ubahn_blick"

var _tag := ""


func _initialize() -> void:
	super()
	_tag = _arg("tag", "blick")
	Engine.set_meta(&"weather_forced", _arg("wetter", "schnee"))


func _arg(key: String, other := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.trim_prefix(key + "=")
	return other


func _use_map() -> String:
	var file := _arg("karte")
	if file.is_empty():
		return Maps.use(20.0)
	var dir := MapStore.user_dir(DIR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	DirAccess.copy_absolute(
		ProjectSettings.globalize_path(file), ProjectSettings.globalize_path(dir + "/karte.json")
	)
	MapSource.active_dir = dir
	MapSource.reset()
	return dir


func _ride() -> void:
	var hall: Object = _metro.layout.halls[0]
	for h: Object in _metro.layout.halls:
		if h.name == _arg("halt", "Friesenplatz"):
			hall = h
	var stairs: Object = _stairs(hall)
	var top: Vector3 = stairs.xf * Vector3(0, 0, -7.5)
	_modes.put(Vector2(top.x, top.z), 0.0, PlayerModeSwitch.Mode.FUSS)
	await _seconds(8.0)
	if OS.get_cmdline_user_args().has("vorschau"):
		var build: Object = _world.get_node("BuildMode")
		build.enter_build()
		build.cam.jump_to(Vector2(top.x, top.z), 90.0)
		await _seconds(6.0)
		build.enter_preview()
		await _seconds(4.0)
		_metro = _world.get_node("PixelViewport/SubViewport/Scene3D/UBahn")
		_modes.put(Vector2(top.x, top.z), 0.0, PlayerModeSwitch.Mode.FUSS)
	await _seconds(28.0)
	_report(hall)
	await _street(hall, stairs)
	await _walk(stairs.xf * Vector3(0, 0, -5.2), 6.0)
	var foot: Vector3 = stairs.xf * Vector3(0, -5, 8.0)
	await _walk(foot, 14.0)
	_check("unten", _metro.walk.below(), _at())
	var side := signf((hall.xf.affine_inverse() * foot).x)
	await _into_hall(hall, foot, side)
	await _platforms(hall)
	if OS.get_cmdline_user_args().has("zug"):
		await _walk(hall.xf * Vector3(side * 5.0, 0.95, 4.0), 25.0)
		if await _board(hall, side):
			await _inside(_metro.walk.train)


## Where the parts of each entrance ended up (m above the opening).
func _report(hall: Object) -> void:
	for station: Object in _metro.stations:
		if station.hall != hall:
			continue
		for mouth: Node in station.mouths.get_children():
			if mouth is MetroMouth:
				var box: Node3D = mouth.get_child(0)
				print("UBAHN Eingang %s Teil %s" % [mouth.position, box.position])
	for s: Object in _metro.layout.shafts:
		if s.station == hall.id:
			var life: Object = _world.get_node("PixelViewport/SubViewport/Scene3D/CityLife")
			var front: Vector3 = s.xf * Vector3(0, 0, -4.75)
			var ground: float = life.road.ground_at(front.x, front.z)
			var road: float = life.road.height_at(front.x, front.z)
			print("UBAHN Schacht %s Boden %.3f Straße %.3f" % [s.xf.origin, ground, road])


func _street(hall: Object, s: Object) -> void:
	await _view(
		_tag + "_1_eingang", null, s.xf * Vector3(3.2, 2.6, -8.5), s.xf * Vector3(0, 0.6, 0)
	)
	await _view(_tag + "_2_hinten", null, s.xf * Vector3(-4.0, 3.2, 8.5), s.xf * Vector3(0, 0.6, 0))
	await _view(_tag + "_3_luft", null, hall.xf * Vector3(4, 26, -40), hall.xf * Vector3(0, 6, 0))
	await _view(_tag + "_4_augen", null, s.xf * Vector3(0, 1.7, -7.5), s.xf * Vector3(0, 0.4, 0))


func _platforms(hall: Object) -> void:
	for side: float in [-1.0, 1.0]:
		var n := "%s_5_%s" % [_tag, "links" if side < 0.0 else "rechts"]
		for z: float in [-1.0, 1.0]:
			var from: Vector3 = hall.xf * Vector3(side * 2.6, 2.6, z * 5.0)
			await _view(
				n + ("a" if z < 0 else "b"),
				null,
				from,
				hall.xf * Vector3(side * 7.4, 2.2, z * 12.0)
			)
		var mid: Vector3 = hall.xf * Vector3(side * 1.5, 2.6, 0.0)
		await _view(n + "_mitte", null, mid, hall.xf * Vector3(side * 7.4, 2.2, 0.0))


func _inside(t: Object) -> void:
	await _view(_tag + "_6_laengs", t, Vector3(0.35, 2.55, 6.6), Vector3(0.0, 2.1, -6.0))
	await _view(_tag + "_7_ende", t, Vector3(-0.3, 2.4, -3.2), Vector3(0.0, 2.1, -7.3))
	await _view(_tag + "_8_griffe", t, Vector3(-0.5, 2.3, 2.2), Vector3(0.7, 2.4, -1.5))
	await _view(_tag + "_9_gegen", t, Vector3(0.3, 2.4, 3.2), Vector3(0.0, 2.1, 7.3))
	await _shot(_tag + "_10_figur", t.cars[1] * Vector3(0, 1.5, -6.0))
