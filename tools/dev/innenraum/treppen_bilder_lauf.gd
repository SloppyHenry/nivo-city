extends Node
## Sequence for [code]treppen_bilder.gd[/code].

const DIR := "user://treppen_bilder/"
const EYE := 1.75

var _modes: PlayerModeSwitch = null
var _game: InteriorGame = null
var _cam: Camera3D = null
var _model := "stadtbauten/gruenderzeit"


func start(args: PackedStringArray) -> void:
	for a: String in args:
		if a.begins_with("--modell="):
			_model = a.trim_prefix("--modell=")
	if not await _boot():
		print("TREPPEN: Welt nicht bereit")
		return
	await _wait(12.0)
	_cam = Camera3D.new()
	_cam.fov = 78.0
	_cam.near = 0.05
	_modes.avatar.get_parent().add_child(_cam)  # the 3D world has its own viewport
	for i: int in _game.site_count():
		if _game.streamer.site_key(i) == _model:
			await _climb(i)
			break
	print("TREPPEN FERTIG")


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


func _climb(site: int) -> void:
	var s := _game.streamer
	var xf := s.site_transform(site)
	var front := s.door_world(site) + s.door_outward(site) * 3.0
	_modes.put(Vector2(front.x, front.z), 0.0, 1)
	await _until(func() -> bool: return s.room_of(site) != null)
	await _wait(3.0)
	var root := (load(BuildingAssets.path(_model)) as PackedScene).instantiate()
	var flights: Array = JSON.parse_string(str(GlbMeta.extras(root)[InteriorStairwell.FLIGHTS]))
	root.free()
	for i: int in flights.size():
		var way: Array = flights[i]["weg"]
		for n: int in [0, 3, way.size() - 1]:
			var at := _point(way[n])
			var ahead := _point(way[mini(n + 1, way.size() - 1)]) if n < way.size() - 1 else at
			if ahead.is_equal_approx(at):
				ahead = at + Vector3(0, 0, -1)
			_modes.avatar.global_position = xf * (at + Vector3.UP * 0.1)
			await _wait(1.2)
			var eye := at + Vector3.UP * EYE
			var flat := Vector3(ahead.x - at.x, 0, ahead.z - at.z).normalized()
			var label := "%d_%d" % [i, n]
			await _shot(xf, eye - flat * 0.3, eye + flat * 2.0 + Vector3.UP * 0.4, label + "_vor")
			await _shot(xf, eye - flat * 0.3, eye + flat + Vector3.UP * 1.6, label + "_hoch")
			var room := s.room_of(site)
			print(
				(
					"TREPPE %s Etage %d Ort %s"
					% [label, room.current_floor if room else -1, _game.place]
				)
			)


func _point(p: Array) -> Vector3:
	return Vector3(float(p[0]), float(p[2]), -float(p[1]))


func _shot(xf: Transform3D, from: Vector3, to: Vector3, label: String) -> void:
	_cam.global_position = xf * from
	_cam.look_at(xf * to)
	_cam.make_current()
	await _wait(1.0)
	_cam.make_current()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(DIR + label + ".png")


func _until(done: Callable) -> void:
	var t_end := Time.get_ticks_msec() + 15000
	while not done.call() and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
