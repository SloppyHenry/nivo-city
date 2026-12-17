extends SceneTree
## Water and streets (Paket 1): after generating mountains, a river is drawn across a street
## on a slope and a lake is filled next to a street. Prints street height, water level, carved
## bed and natural ground at every crossing and takes pictures into .tmp/shots/. Needs a window:
##   godot --path . --script tools/dev/abnahme/wasser_strasse_test.gd
## Output "WASSER-STRASSE …"; untyped (--script).

var _bm: Node = null


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	TestKarte.setup(_bm, "wasser_strasse")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	var t: Object = _bm.get("terrain")
	var gen := {"seed": 11, "huegel": 0.8, "berge": 1.4, "taeler": 0.6}
	t.bar.emit_signal("generate_pressed", gen)
	while t.gen.is_running():
		await process_frame
	await _idle()
	var road := _sloped_road()
	print("WASSER-STRASSE Straße am Hang: %s" % str(road))
	if road.is_empty():
		quit(1)
		return
	var w: Object = _bm.get("input_handler").water
	_bm.get("dock").emit_signal("tool_selected", &"water")
	await process_frame
	var p: Vector2 = road[0]
	var d: Vector2 = road[1]
	var side := Vector2(-d.y, d.x)
	w.points = PackedVector2Array([p + side * 90.0, p, p - side * 90.0])
	w.finish_river()
	await _idle()
	var f: Object = t.field
	for line: String in WasserPfad.crossings(f, _bm.get("roads").editor.plan, f.waters.rivers[0]):
		print("WASSER-STRASSE KREUZUNG " + line)
	await _shot(p, 70.0, "kreuzung_nah")
	await _shot(p, 220.0, "kreuzung")
	print("WASSER-STRASSE ENDE")
	TestKarte.cleanup()
	quit(0)


## [point, direction] of a street piece lying on the terrain on a slope (> 5 m height
## difference across 80 m), at least 8 m above the sea, or [].
func _sloped_road() -> Array:
	var f: Object = _bm.get("terrain").field
	for r: Object in _bm.get("roads").editor.plan.roads:
		for j: int in range(0, r.points.size() - 1):
			var a := Vector2(r.points[j].x, r.points[j].z)
			var b := Vector2(r.points[j + 1].x, r.points[j + 1].z)
			if a.distance_to(b) < 20.0:
				continue
			var m := (a + b) * 0.5
			var dir := (b - a).normalized()
			var y: float = (r.points[j].y + r.points[j + 1].y) * 0.5
			if absf(y - f.height_at(m.x, m.y)) > 1.5 or y < 8.0:
				continue
			var s := Vector2(-dir.y, dir.x) * 40.0
			if absf(f.height_at(m.x + s.x, m.y + s.y) - f.height_at(m.x - s.x, m.y - s.y)) > 5.0:
				return [m, dir]
	return []


func _idle() -> void:
	var t: Object = _bm.get("terrain")
	var n := 0
	while (t.is_busy() or t.view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3600:
		await process_frame
		n += 1


func _shot(p: Vector2, above: float, name: String) -> void:
	WasserPfad.look(_bm.get("cam"), _bm.get("terrain").field, p, above)
	await _idle()
	for i: int in 12:
		await process_frame
	root.get_texture().get_image().save_png("res://.tmp/shots/wasser_%s.png" % name)
