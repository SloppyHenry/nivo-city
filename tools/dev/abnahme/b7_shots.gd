extends SceneTree
## B7: Bilder für die Abnahme im Bau-Modus (Fenster nötig). Untypisiert (--script).
##   godot --path . --script tools/dev/abnahme/b7_shots.gd -- <far|bruecke|hang|karte>
## Bilder: .gyro_tmp/shots/b7_<name>.png

var _bm: Node = null
var _args := OS.get_cmdline_user_args()


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	var roads: Object = _bm.get("roads")
	while not roads.store.is_ready():
		await process_frame
	await _frames(30)
	if "bauen" in _args:
		await _build_bridge()
	if "bruecke" in _args or "hang" in _args:
		_bm.get("dock").set("visible", false)
		_bm.get("roads").get("layer").set("visible", false)
	if "far" in _args:
		await _far()
	if "bruecke" in _args:
		await _bridge()
	if "hang" in _args:
		await _hang()
	if "karte" in _args:
		await _map_views()
	quit(0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(8)
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/b7_%s.png" % name)
	print("B7 BILD ", name)


func _jump(p: Vector2, h: float, wait: int = 40) -> void:
	_bm.get("cam").call("jump_to", p, h)
	await _frames(wait)


func _far() -> void:
	for h: float in [300.0, 400.0, 480.0, 600.0]:
		await _jump(Vector2(0.0, -100.0), h)
		await _shot("fern_%d" % int(h))


## Motive aus dem Straßengraph: höchste Brücken und steilste Straßenstücke.
func _spots() -> Dictionary:
	var roads: Object = _bm.get("roads")
	roads.call("prepare_graph")
	await _frames(60)
	var graph: Object = roads.get("_graph")
	var ground: Object = roads.get("_far").get("ground")
	var bridges: Array = []
	var steep: Array = []
	if graph == null or ground == null:
		return {"bridges": bridges, "steep": steep}
	for e: Object in graph.get("edges"):
		var pts: PackedVector3Array = e.get("points")
		for k: int in range(0, pts.size() - 1):
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			var clear: float = a.y - float(ground.call("height_at", a.x, a.z))
			if clear > 1.5:
				bridges.append([clear, Vector2(a.x, a.z)])
			var d := Vector2(b.x - a.x, b.z - a.z).length()
			if d > 3.0:
				steep.append([absf(b.y - a.y) / d, Vector2(a.x, a.z)])
	bridges.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	steep.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	return {"bridges": bridges, "steep": steep}


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _click(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	_mouse(m)
	await _frames(2)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		_mouse(e)
	await _frames(2)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		root.push_input(e)
	await _frames(2)


## Baut wie der Spieler eine Straße über den Kanal (Werkzeug 1) und fotografiert sie.
func _build_bridge() -> void:
	await _jump(Vector2(0.0, -446.0), 200.0, 6)
	_bm.get("dock").emit_signal("tool_selected", &"street")
	await _frames(2)
	await _key(KEY_1)
	await _click(Vector2(320, 40))
	await _click(Vector2(320, 340))
	print("B7 Segmente ", _bm.get("map").get("segments").size())
	await _key(KEY_ESCAPE)
	print("B7 nach Esc ", is_instance_valid(_bm))
	var roads: Object = _bm.get("roads")
	var n := 0
	while roads.get("editor").call("is_busy") and n < 600:
		await process_frame
		n += 1
	await _frames(120)
	_bm.get("dock").set("visible", false)
	_bm.get("roads").get("layer").set("visible", false)
	await _jump(Vector2(0.0, -446.0), 55.0, 60)
	await _shot("bruecke_gebaut")
	_bm.get("cam").set("yaw", 90.0)
	_bm.get("cam").call("jump_to", Vector2(0.0, -446.0), 45.0)
	await _frames(40)
	await _shot("bruecke_gebaut_seite")


func _bridge() -> void:
	var spots: Dictionary = await _spots()
	var list: Array = spots["bridges"]
	print("B7 Brueckenpunkte ", list.size())
	var used: Array = []
	if list.is_empty():
		used.append(Vector2(225.0, -446.0))
	for item: Array in list:
		var p: Vector2 = item[1]
		var fresh := true
		for q: Vector2 in used:
			if q.distance_to(p) < 150.0:
				fresh = false
		if fresh and used.size() < 2:
			used.append(p)
	for n: int in used.size():
		print("B7 Bruecke ", used[n])
		_bm.get("cam").set("yaw", 0.0)
		await _jump(used[n], 70.0, 60)
		await _shot("bruecke_%d" % n)


func _hang() -> void:
	var spots: Dictionary = await _spots()
	var list: Array = spots["steep"]
	var used: Array = []
	for item: Array in list:
		var p: Vector2 = item[1]
		var fresh := true
		for q: Vector2 in used:
			if q.distance_to(p) < 200.0:
				fresh = false
		if fresh and used.size() < 3:
			used.append(p)
			print("B7 Steil ", item[0], " ", p)
	for n: int in used.size():
		await _jump(used[n], 60.0, 100)
		await _shot("hang_%d" % n)


func _map_views() -> void:
	await _jump(_bm.get("map").get("bounds").get_center(), 900.0, 120)
	await _shot("karte_900")
	await _jump(Vector2(0.0, 0.0), 250.0, 60)
	await _shot("karte_kern")
