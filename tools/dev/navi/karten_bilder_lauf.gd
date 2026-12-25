extends "res://tools/dev/navi/navi_spiel_lauf.gd"
## Sequence for [code]karten_bilder.gd[/code].

## Where the player stands and goes on the default map.
const START := Vector2(-44, -190)
const GOAL := Vector2(190, -415)
const NEAR := Vector2(-20, -345)

var _label := ""


func start(label := "bild", own := false) -> void:
	_label = label
	if not await _boot():
		print("KARTENBILDER Welt nicht bereit")
		return
	_resize()
	var city := Rect2(-1034, -608, 2980, 1962)
	var from := START
	var to := GOAL
	var near := NEAR
	if own:
		city = _extent()
		from = _road_near(city.get_center())
		to = _road_near(city.get_center() + city.size * 0.2)
		near = (from + to) * 0.5
	_modes.put(from, PI, PlayerModeSwitch.Mode.FUSS)
	await _wait(3.0)
	_big._go(to, "Schallplatten")
	await _wait(2.0)
	await _picture("mini")
	_key(KEY_M)
	await _wait(0.6)
	_look(_big, near, 185.0)
	await _wait(1.0)
	await _picture("nah")
	_look(_big, near, 110.0)
	await _wait(1.0)
	await _picture("naeher")
	if _big.has_method(&"fit_city"):
		_big.call(&"fit_city")
	else:
		_look(_big, city.get_center(), city.size.y * 0.53)
	await _wait(1.0)
	await _picture("stadt")
	_key(KEY_M)
	await _wait(0.3)
	var service := get_tree().current_scene.get_node_or_null("TaxiService") as TaxiService
	if service != null:
		service.map.open()
		_look(service.map, near, 420.0)
		service.map._go(to, "Kartenpunkt")
		await _wait(1.5)
		await _picture("taxi")
	print("KARTENBILDER fertig ", _label)


## The settings set their own window size at the start; take the one of the command line.
func _resize() -> void:
	var args := OS.get_cmdline_user_args()
	for a: String in args:
		if a.begins_with("size="):
			var parts := a.trim_prefix("size=").split("x")
			get_tree().root.size = Vector2i(int(parts[0]), int(parts[1]))


func _look(map: NaviMap, at: Vector2, metres: float) -> void:
	map._followed = false
	map.view = at
	map.range_m = metres
	map.settle()


func _extent() -> Rect2:
	return _mini.city.bounds


func _road_near(at: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var d := INF
	for i: int in _mini.city.streets.size():
		if _mini.city.classes[i] >= StreetGraph.Class.LANE:
			continue
		for p: Vector2 in _mini.city.streets[i]:
			if p.distance_to(at) < d:
				d = p.distance_to(at)
				best = p
	return best


func _picture(part: String) -> void:
	for i: int in 3:
		await RenderingServer.frame_post_draw
	var shot := get_tree().root.get_texture().get_image()
	shot.save_png("res://.tmp/karten/%s_%s.png" % [_label, part])
