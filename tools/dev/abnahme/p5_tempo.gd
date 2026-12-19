extends SceneTree
## Time from "generate terrain" until streets and houses follow, split into phases:
## generator, tile meshes, house cells, street follow (one job), fine terrain stage and the
## background street rebuild. Runs on older states of the editor too (no new classes).
##   godot --path . --script tools/dev/abnahme/p5_tempo.gd [-- <params as JSON>]
## Output "P5 TEMPO <phase>_ms=…". Untyped (--script).

const CACHE_DIR := "user://cache"


func _initialize() -> void:
	for f: String in DirAccess.get_files_at(CACHE_DIR):
		if f.begins_with("gelaendestrassen"):
			DirAccess.remove_absolute(CACHE_DIR.path_join(f))
	change_scene_to_file("res://src/build/build_world.tscn")
	_go()


func _go() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var bm: Node = current_scene.get_node("BuildMode")
	MapLibrary.root = "user://karten_p5_test"
	var roads: Object = bm.get("roads")
	roads.get("session").set("map_id", "testkarte")
	var t: Object = bm.get("terrain")
	while not roads.get("store").call("is_ready"):
		await process_frame
	await _idle(t, roads)
	bm.get("cam").call("jump_to", Vector2(450.0, 300.0), 900.0)
	for i: int in 10:
		await process_frame
	var params := {"seed": 11, "huegel": 0.8, "berge": 0.9, "taeler": 0.6}
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		params = JSON.parse_string(args[0])
	await _measure(t, roads, params)
	quit(0)


func _idle(t: Object, roads: Object) -> void:
	var n := 0
	while _busy(t, roads) and n < 12000:
		await process_frame
		n += 1


func _busy(t: Object, roads: Object) -> bool:
	return t.call("is_busy") or t.get("view").call("is_busy") or roads.get("editor").call("is_busy")


func _measure(t: Object, roads: Object, params: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	t.get("bar").emit_signal("generate_pressed", params)
	while t.get("gen").call("is_running"):
		await process_frame
	var marks := {"generator": _ms(t0)}
	var kinds := _wrap(t)
	var batch := {"stapel": 0, "bauen_ms": 0.0, "einfuegen_ms": 0.0, "fenster": 0, "zellen": 0}
	var editor: Object = roads.get("editor")
	editor.connect(
		"rebuilt",
		func(_tiles: Array, _lines: Array) -> void:
			var rb: Object = editor.get("rebuild")
			batch["stapel"] += 1
			batch["bauen_ms"] += float(rb.get("t_build"))
			batch["einfuegen_ms"] += float(rb.get("t_replace"))
			batch["fenster"] += int(rb.get("last_windows"))
			batch["zellen"] += int(rb.get("last_cells"))
	)
	var frames := 0
	var main_ms := 0.0
	while _busy(t, roads) and frames < 20000:
		await process_frame
		frames += 1
		main_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		if not marks.has("warteschlange") and t.get("queue").call("is_empty"):
			marks["warteschlange"] = _ms(t0)
		if (
			marks.has("warteschlange")
			and not marks.has("fein")
			and not t.get("view").call("is_busy")
		):
			marks["fein"] = _ms(t0)
		if marks.has("warteschlange") and not marks.has("strassen_bg"):
			if not roads.get("editor").call("is_busy"):
				marks["strassen_bg"] = _ms(t0)
	marks["gesamt"] = _ms(t0)
	for k: String in kinds:
		marks["job_" + k] = kinds[k]
	for k: String in batch:
		marks[k] = snappedf(float(batch[k]), 1.0)
	marks["bilder"] = frames
	marks["hauptthread_ms"] = snappedf(main_ms, 1.0)
	marks["kacheln"] = t.get("field").call("tile_count")
	print("P5 TEMPO ", JSON.stringify(marks))


func _ms(t0: int) -> float:
	return snappedf(float(Time.get_ticks_usec() - t0) / 1000.0, 1.0)


## Wraps the queued jobs (tiles first, then house cells, the street follow last) to time
## them by kind.
func _wrap(t: Object) -> Dictionary:
	var q: Object = t.get("queue")
	var items: Array = q.get("_items")
	var n: Vector2i = t.get("field").call("tile_count")
	var sums := {"kacheln": 0.0, "haeuser": 0.0, "strassen": 0.0}
	for i: int in items.size():
		var kind := (
			"kacheln" if i < n.x * n.y else ("strassen" if i == items.size() - 1 else "haeuser")
		)
		var job: Callable = items[i]
		items[i] = func() -> void:
			var s := Time.get_ticks_usec()
			job.call()
			sums[kind] += float(Time.get_ticks_usec() - s) / 1000.0
	return sums
