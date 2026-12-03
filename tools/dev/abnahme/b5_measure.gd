extends SceneTree
## B5-Messung im Bau-Modus: Pinselstrich (Sofortbild), Strichende (Straßen/Häuser sichtbar,
## Endzustand), Generator, Teilneubau gegen Gesamtbau. Start:
##   godot --headless --path . --script tools/dev/abnahme/b5_measure.gd
## Untypisiert (--script). Ausgabe "B5 ..." je Messwert.

var _bm: Node
var _t: Object
var _times := {}


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _rec(label: String, ms: float) -> void:
	if not _times.has(label):
		_times[label] = []
	_times[label].append(ms)


func _run() -> void:
	for i: int in 150:
		await process_frame
	_bm = current_scene.get_node("BuildMode")
	_t = _bm.get("terrain")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	var rd: Object = _bm.get("roads")
	rd.prepare_graph()
	while rd._graph_task < 0 or not WorkerThreadPool.is_task_completed(rd._graph_task):
		await process_frame
	print("B5 flach: %s, Zellen %d x %d" % [_t.field.is_flat(), _t.field.cols, _t.field.rows])
	var flat_before: int = _bm.get("roads").editor.plan.roads.size()
	_t.set_active(true)
	await _strokes()
	_equal_houses()
	await _switch("nach Strichen")
	await _generator()
	_equal_houses()
	await _switch("nach Generator")
	for k: String in _times:
		var v: Array = _times[k]
		v.sort()
		print(
			(
				"B5 %s: n=%d median %.1f ms max %.1f ms"
				% [k, v.size(), v[v.size() / 2], v[v.size() - 1]]
			)
		)
	print("B5 Warnungen: %d" % _t.warnings.size())
	print(
		(
			"B5 Straßen im Plan: %d (vorher %d)"
			% [_bm.get("roads").editor.plan.roads.size(), flat_before]
		)
	)
	quit()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _stroke(c: Vector2, mode: int, steps: int) -> void:
	_t.brush.mode = mode
	_t.brush.radius = 60.0
	_t.brush.strength = 1.5
	_t.motion(c)
	var t0 := Time.get_ticks_usec()
	_t.press()
	_rec("Pinsel erster Stempel (Sofortbild)", float(Time.get_ticks_usec() - t0) / 1000.0)
	for i: int in steps:
		_t.motion(c + Vector2(i * 6.0, 0.0))
		var t1 := Time.get_ticks_usec()
		_t.process()
		_rec("Pinsel je Bild beim Ziehen", float(Time.get_ticks_usec() - t1) / 1000.0)
		await process_frame
	var t2 := Time.get_ticks_usec()
	_t.release()
	_rec("Strichende: Straßen und Häuser sichtbar", float(Time.get_ticks_usec() - t2) / 1000.0)
	var t3 := Time.get_ticks_usec()
	var tr := -1.0
	while _t.view.is_busy() or _bm.get("roads").editor.is_busy():
		if tr < 0.0 and not _bm.get("roads").editor.is_busy():
			tr = float(Time.get_ticks_usec() - t3) / 1000.0
		await process_frame
	print("B5 Straßen fertig nach %.0f ms" % tr)
	_rec("Strichende bis Endzustand (Hintergrund)", float(Time.get_ticks_usec() - t3) / 1000.0)
	print(
		(
			"B5 Endzustand %.0f ms Fenster %d bauen %.0f einsetzen %.0f"
			% [
				float(Time.get_ticks_usec() - t3) / 1000.0,
				_bm.get("roads").editor.rebuild.last_windows,
				_bm.get("roads").editor.rebuild.t_build,
				_bm.get("roads").editor.rebuild.t_replace
			]
		)
	)


func _strokes() -> void:
	for k: int in 4:
		await _stroke(Vector2(-200.0 + k * 30.0, 100.0 + k * 40.0), 0, 20)
	await _stroke(Vector2(-150, 200), 2, 10)
	await _stroke(Vector2(-150, 200), 3, 10)
	await _stroke(Vector2(300, -100), 4, 15)
	await _stroke(Vector2(300, 100), 6, 5)
	print("B5 Kacheln mit Mesh: %d, Warnungen %d" % [_t.view.tile_count, _t.warnings.size()])


func _generator() -> void:
	var t0 := Time.get_ticks_usec()
	_t.generate({"seed": 3, "huegel": 0.6, "berge": 0.5, "taeler": 0.5})
	while _t.gen.is_running():
		await process_frame
	_rec(
		"Generator ganze Karte (Rechnen bis Gelände da)", float(Time.get_ticks_usec() - t0) / 1000.0
	)
	var worst := 0.0
	var last := Time.get_ticks_usec()
	while _t.is_busy() or _t.view.is_busy() or _bm.get("roads").editor.is_busy():
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, float(now - last) / 1000.0)
		last = now
	var rb: Object = _bm.get("roads").editor.rebuild
	print(
		(
			"B5 Endneubau: bauen %.0f einsetzen %.0f flush %.0f ms, %d Fenster"
			% [rb.t_build, rb.t_replace, rb.t_flush, rb.last_windows]
		)
	)
	_rec(
		"Generator bis alles nachgeführt (Hintergrund)", float(Time.get_ticks_usec() - t0) / 1000.0
	)
	_rec("Generator längster Bildabstand beim Nachführen", worst)


func _switch(tag: String) -> void:
	while _t.is_busy() or _t.view.is_busy() or _bm.get("roads").editor.is_busy():
		await process_frame
	var roads: Object = _bm.get("roads")
	roads.prepare_graph()
	while roads._graph_task >= 0 and not WorkerThreadPool.is_task_completed(roads._graph_task):
		await process_frame
	_bm.call("enter_play")
	print(
		(
			"B5 Bauen->Spielen %s: %.0f ms (Spurnetz %.0f ms)"
			% [tag, _bm.get("last_switch_ms"), roads.lanes_ms]
		)
	)
	_bm.call("enter_build")
	await _frames(3)


## Teilneubau gegen Gesamtbau bei den Häusern: Höhe aus den Strichen = Höhe frisch gerechnet.
func _equal_houses() -> void:
	var cells: Object = _bm.get("houses").cells
	var bad := 0
	var n := 0
	for p: Object in cells.houses_near(Vector2(500, 300), 5000.0, false):
		var fresh := TerrainFollow.house_height(
			_t.field, Vector2(p.transform.origin.x, p.transform.origin.z), p.footprint
		)
		n += 1
		if absf(float(p.get_meta(&"ty", 0.0)) - fresh) > 0.001:
			bad += 1
	print("B5 Häuser Teilneubau gegen Gesamtbau: %d geprüft, %d Abweichungen" % [n, bad])
