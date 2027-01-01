extends "res://tools/dev/innenraum/laden_wahl_lauf.gd"
## Sequence for [code]gehweg_licht.gd[/code].

const OUT := "user://gehweg_licht/"
## Next to this place (x, z) stands the shop, and the lamp.
const PLACE := Vector2(-278.2, -194.6)
const WEATHER: Array[String] = ["klar", "regen"]
const FRAMES := 90
const TURNS := 3


func start(_args: PackedStringArray = []) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not await _boot():
		print("GEHWEG: Welt nicht bereit")
		return
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.05
	_modes.avatar.get_parent().add_child(_cam)
	var site := _site()
	var xf := _game.streamer.site_transform(site)
	_model = _game.streamer.site_key(site)
	var door := Vector3(ShopSigns.door_of(_model), 0.0, BuildingAssets.rect(_model).position.y)
	print("GEHWEG: %s bei %s" % [_model, xf * door])
	var stand := xf * (door + Vector3(-1.5, 0.0, -2.2))
	_modes.put(Vector2(stand.x, stand.z), 0.0, 1)
	await _wait(14.0)
	var lamp := _lamp(stand)
	var views := _views(xf, door, lamp)
	views["kreuzung"] = _junction()
	for sky: String in WEATHER:
		WeatherView.forced = sky
		# The world only follows a new camera while it runs.
		_look(views["laden"])
		await _wait(20.0)
		await _no_flash()
		get_tree().paused = true
		for view: String in views:
			await _compare(views[view], "%s_%s" % [view, sky])
		get_tree().paused = false
	print("GEHWEG FERTIG")


func _views(xf: Transform3D, door: Vector3, lamp: Vector3) -> Dictionary:
	return {
		"laden": [xf * (door + Vector3(5.0, 1.8, -4.6)), xf * (door + Vector3(-3.0, 0.3, -1.4))],
		"front": [xf * (door + Vector3(0.5, 2.0, -9.0)), xf * (door + Vector3(-0.5, 0.8, 0.0))],
		"laterne": [lamp + Vector3(6.0, 2.2, 5.0), lamp + Vector3(0.0, 0.4, 0.0)],
	}


## A pause would keep a flash of lightning in the sky.
func _no_flash() -> void:
	var sky := get_tree().current_scene.find_children("*", "WeatherView", true, false)
	while not sky.is_empty() and float(sky[0].get(&"_flash")) > 0.0:
		await get_tree().process_frame


## Off and on in turns, so that both meet the same load.
func _compare(view: Array, label: String) -> void:
	var sum := Vector2.ZERO
	for turn: int in TURNS:
		for on: bool in [false, true]:
			StreetLight.use(on, get_tree())
			var gpu: float = await _picture(view, "%s_%s" % [label, "neu" if on else "jetzt"])
			sum += Vector2(0.0, gpu) if on else Vector2(gpu, 0.0)
	sum /= TURNS
	print("GEHWEG MITTEL %s: aus %.2f an %.2f, mehr %.2f ms" % [label, sum.x, sum.y, sum.y - sum.x])


## View from above the pavement onto the nearest junction with traffic lights.
func _junction() -> Array:
	var life := get_tree().current_scene.find_children("*", "CityLife", true, false)[0] as CityLife
	var net := life.router.net
	var best := Vector3.ZERO
	var from := Vector3.ZERO
	var least := INF
	for i: int in net.pieces.size():
		var piece := net.pieces[i]
		var end := net.point_at(i, piece.length)
		var away := Vector2(end.x, end.z).distance_to(PLACE)
		if piece.light >= 0 and away < least:
			least = away
			best = end
			from = net.point_at(i, maxf(piece.length - 12.0, 0.0))
	return [from + Vector3.UP * 4.0, best + (best - from).normalized() * 8.0]


## The nearest shop to [constant PLACE].
func _site() -> int:
	var best := -1
	var least := INF
	for i: int in _game.site_count():
		var o := _game.streamer.site_transform(i).origin
		var d := Vector2(o.x, o.z).distance_to(PLACE)
		if d < least and HouseKind.is_shop(_game.streamer.site_key(i)):
			least = d
			best = i
	return best


func _lamp(near: Vector3) -> Vector3:
	var life := get_tree().current_scene.find_children("*", "StreetLamps", true, false)
	var best := near
	var least := INF
	for foot: Vector3 in (life[0] as StreetLamps).layout.positions:
		if foot.distance_to(near) < least:
			least = foot.distance_to(near)
			best = foot
	return best


func _look(view: Array) -> void:
	_cam.global_position = view[0]
	_cam.look_at(view[1])
	_cam.make_current()


func _picture(view: Array, label: String) -> float:
	_look(view)
	await _wait(1.0)
	_cam.make_current()
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var port := _cam.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(port, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for i: int in 10:
		await get_tree().process_frame
	var gpu := 0.0
	var from := Time.get_ticks_usec()
	for i: int in FRAMES:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(port)
	var frame := (Time.get_ticks_usec() - from) / 1000.0 / FRAMES
	print("GEHWEG %s: Bild %.2f ms, GPU %.2f ms" % [label, frame, gpu / FRAMES])
	_save(label)
	return gpu / FRAMES


func _save(label: String) -> void:
	get_tree().root.get_texture().get_image().save_png(OUT + label + ".png")
