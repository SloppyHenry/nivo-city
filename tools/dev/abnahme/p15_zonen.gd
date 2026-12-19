extends SceneTree
## Window test of package 15 (--script, untyped like b6_pad_test): with the mouse draws a zone,
## sets its style, fills a block with "Viertel füllen" (only models of the style), sets a petrol
## station and a second player start; then the same with the gamepad only (A on the map, D-pad
## down into the bar, A on "Fertig" / "Weiterer Start"). Steam Deck profile: SteamDeck=1.
##   godot --path . --script tools/dev/abnahme/p15_zonen.gd
## Output "P15 ok|FEHLER <Name>", last line "P15 ERGEBNIS n/m"; images in .tmp/shots/.

const PadPart := preload("res://tools/dev/abnahme/p15_zonen_pad.gd")
var _bm: Node = null
var _map: Object = null
var _cam: Object = null
var _dock: Node = null
var _pad: Object = null
var _areas: Object = null
var _ok := 0
var _total := 0
var _device := 0
## A point on a long street and the direction across it.
var spot := Vector2.ZERO
var across := Vector2.RIGHT


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await frames(320)
	_bm = current_scene.get_node_or_null("BuildMode") if current_scene != null else null
	if _bm == null:
		check("Szene geladen", false)
		_finish()
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_map = _bm.get("map")
	_cam = _bm.get("cam")
	_dock = _bm.get("dock")
	_pad = _bm.get("b6").get("pad")
	_areas = _bm.get("b6").get("areas")
	_pick_spot()
	_cam.call("jump_to", spot, 260.0)
	await frames(40)
	await _mouse_zone()
	await _mouse_fill()
	await _mouse_place_and_start()
	await shot("p15_maus")
	await PadPart.run(self)
	await shot("p15_pad")
	_finish()


func _finish() -> void:
	print("P15 ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func frames(n: int) -> void:
	for i: int in n:
		await process_frame


func check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("P15 %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func tool(id: StringName) -> void:
	_dock.call("set_tool", id)
	_dock.emit_signal("tool_selected", id)
	await frames(10)


## Screen point of the ground at [param p] (window coordinates).
func screen(p: Vector2) -> Vector2:
	var f: Object = _bm.get("terrain").get("field")
	var y: float = f.call("height_at", p.x, p.y) if f != null else 0.0
	var k := Vector2(_bm.get("_sv").size) / root.get_visible_rect().size
	return _cam.call("unproject_position", Vector3(p.x, y, p.y)) / k


func click(p: Vector2) -> void:
	var at := screen(p)
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	Input.parse_input_event(m)
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(4)


func key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(4)


func press_bar(bar_name: String, button: String) -> bool:
	var b := _dock.find_child(bar_name, true, false)
	var btn: Button = b.find_child(button, true, false) as Button if b != null else null
	if btn == null:
		return false
	btn.emit_signal("pressed")
	await frames(5)
	return true


## Corners of a square beside the street, [param side] metres into the block.
func square(off: float, size: float) -> Array[Vector2]:
	var along := across.orthogonal()
	var c := spot + across * (off + size * 0.5)
	var h := size * 0.5
	return [
		c - along * h - across * h,
		c + along * h - across * h,
		c + along * h + across * h,
		c - along * h + across * h
	]


func _mouse_zone() -> void:
	await tool(&"zones")
	check("Zonenleiste sichtbar", _dock.find_child("ZonenLeiste", true, false).visible)
	var before: int = (_map.get("zones") as Array).size()
	for p: Vector2 in square(8.0, 70.0):
		await click(p)
	await key(KEY_ENTER)
	var zones: Array = _map.get("zones")
	check("Maus zeichnet Zone", zones.size() == before + 1, str(zones.size()))
	check("Stil wählbar", await press_bar("ZonenLeiste", "Stil"))
	await press_bar("ZonenLeiste", "Stil")
	var style := str((zones[-1] as Dictionary).get("stil", ""))
	check("Zone hat Stil", not style.is_empty(), style)


func _mouse_fill() -> void:
	var zone: Dictionary = (_map.get("zones") as Array)[-1]
	var style := str(zone.get("stil", ""))
	var houses: Object = _bm.get("houses")
	await tool(&"district")
	houses.get("house").set("quarter", "")
	for i: int in 120:
		if houses.get("blocks").call("is_ready"):
			break
		await frames(5)
	var before: Array = (_map.get("buildings_placed") as Array).duplicate(true)
	await click(spot + across * 40.0)
	for i: int in 400:
		if not houses.get("actions").call("is_busy"):
			break
		await frames(3)
	await frames(10)
	var allowed: Array = load("res://src/build/houses/house_catalog.gd").keys_of(style)
	var fresh := 0
	var wrong := 0
	for e: Dictionary in _map.get("buildings_placed"):
		if not e in before:
			fresh += 1
			wrong += 0 if str(e["key"]) in allowed else 1
	var status := str(_dock.find_child("Status", true, false).get("text"))
	check("Viertel füllen baut in der Zone", fresh > 0, "%d neu · %s" % [fresh, status])
	check("nur Modelle des Zonenstils", wrong == 0, "%d fremd (%s)" % [wrong, style])


func _mouse_place_and_start() -> void:
	await tool(&"places")
	await press_bar("OrteLeiste", "Art_tankstelle")
	var before: int = (_map.get("places") as Array).size()
	await click(spot + across * 120.0)
	check("Maus setzt Tankstelle", (_map.get("places") as Array).size() == before + 1)
	await tool(&"start")
	check("Startleiste sichtbar", _dock.find_child("StartLeiste", true, false).visible)
	await press_bar("StartLeiste", "WeitererStart")
	var n: int = (_map.get("starts") as Array).size()
	await click(spot + across.orthogonal() * 60.0)
	var now: int = (_map.get("starts") as Array).size()
	check("Maus setzt zweiten Start", now == n + 1, "%d · %s" % [now, _areas.get("status")])


## A straight drivable segment of 150 m or more, nearest to the map centre.
func _pick_spot() -> void:
	var nodes := {}
	for n: Dictionary in _map.get("nodes"):
		nodes[int(n["id"])] = Vector2(float(n["x"]), float(n["z"]))
	var best := INF
	for seg: Dictionary in _map.get("segments"):
		if str(seg.get("kind", "")) != "strasse" or not (seg.get("points", []) as Array).is_empty():
			continue
		var a: Vector2 = nodes.get(int(seg["a"]), Vector2.INF)
		var b: Vector2 = nodes.get(int(seg["b"]), Vector2.INF)
		if not a.is_finite() or not b.is_finite() or a.distance_to(b) < 150.0:
			continue
		var mid := (a + b) * 0.5
		if mid.length() < best:
			best = mid.length()
			spot = mid
			across = (b - a).normalized().orthogonal()


func shot(file: String) -> void:
	await frames(10)
	var tex := root.get_texture()
	var img: Image = tex.get_image() if tex != null else null
	if img == null:
		print("P15 hinweis: kein Bild (headless)")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots"))
	var suffix := "_deck" if OS.get_environment("SteamDeck") == "1" else ""
	img.save_png("res://.tmp/shots/%s%s.png" % [file, suffix])
