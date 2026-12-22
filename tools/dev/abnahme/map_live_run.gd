extends SceneTree
## Window run for the live connection of the map server (untyped, through tools/dev/start.gd):
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/map_live_run.gd
## Starts the built server, which builds streets, houses, trees and a hill in the open editor;
## then undo, redo and switching off. NIVO_LIVE_HOLD=<s> afterwards keeps the connection open
## for an AI client. Output "ML ok|FEHLER <name>"; pictures in res://.tmp/shots/.

const ROOT := "user://karten_live_test"
const SERVER := "res://native/rust/target/map_mcp/release/nivo-map-mcp"

var _bm: Node = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	MapLibrary.root = ROOT
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	var map := MapTemplates.create(&"leer", 1, 1, "Livetest")
	MapStore.save_map(map, ROOT + "/livetest")
	MapSource.active_dir = ROOT + "/livetest"
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(300)
	_bm = current_scene.get_node_or_null("BuildMode")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_check("aus beim Start", _bm.get_node_or_null("MapLive") == null)
	_bm.dock.map_action.emit("live")
	_check("eingeschaltet", _bm.get_node_or_null("MapLive") != null)
	await _build()
	await _shot("gebaut")
	_bm.cam.jump_to(Vector2(0.0, 130.0), 130.0)
	await _shot("nah")
	await _undo_redo()
	await _hold()
	_bm.dock.map_action.emit("live")
	_check("ausgeschaltet", not FileAccess.file_exists(MapLive.FILE))
	MapLibrary.delete_map("livetest")
	print("ML ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _build() -> void:
	var at := {"map": "@editor"}
	var box := {"x0": -150, "z0": -100, "x1": 150, "z1": 100}
	var out: Array = await _calls(
		[
			["street_grid", at.merged({"area": box, "spacing": 100, "border_class": "MAIN"})],
			["houses_along_street", at.merged({"max": 30, "seed": 2})],
			["plants_scatter", at.merged({"polygon": _FIELD, "preset": "wald", "density": 0.5})],
			[
				"terrain_brush",
				at.merged({"points": [[0, -250]], "radius": 80, "amount": 12, "op": "raise"})
			],
			["map_check", at],
			["map_save", at],
		]
	)
	for a: Array in out:
		_check(a[0], not a[1], a[2])
	_check("Straßen im Editor", _bm.map.segments.size() > 10, str(_bm.map.segments.size()))
	_check("Häuser im Editor", _bm.map.buildings_placed.size() > 10)
	_check("Bäume im Editor", _bm.map.greenery_objects.size() > 10)
	_check("Gelände im Editor", _bm.terrain.field.height_at(0.0, -250.0) > 3.0)
	_check("gespeichert", not _bm.maps.session.dirty)


const _FIELD := [[-250, 120], [250, 120], [250, 220], [-250, 220]]


func _undo_redo() -> void:
	var houses: int = _bm.map.buildings_placed.size()
	for i: int in 3:
		await _calls([["map_undo", {"map": "@editor"}]])
		await _frames(30)
	_check("rückgängig", _bm.map.buildings_placed.is_empty() and _bm.map.terrain.is_empty())
	await _shot("zurueck")
	for i: int in 3:
		_bm.redo()
		await _frames(60)
	_check("wiederholt", _bm.map.buildings_placed.size() == houses)


func _hold() -> void:
	var until := Time.get_ticks_msec() + int(OS.get_environment("NIVO_LIVE_HOLD")) * 1000
	var stop := "res://.tmp/live_stop"
	if until > Time.get_ticks_msec() + 1000:
		print("ML bereit")
	while Time.get_ticks_msec() < until and not FileAccess.file_exists(stop):
		await process_frame
	await _shot("ende")


## Runs tool calls in one server process while the editor goes on; [name, failed, text] each.
func _calls(list: Array) -> Array:
	var dir := ProjectSettings.globalize_path("res://.tmp")
	var f := FileAccess.open(dir + "/live_in.jsonl", FileAccess.WRITE)
	for i: int in list.size():
		var p := {"name": list[i][0], "arguments": list[i][1]}
		f.store_line(
			JSON.stringify({"jsonrpc": "2.0", "id": i, "method": "tools/call", "params": p})
		)
	f.close()
	var cmd := "'%s' --maps-dir '%s' < '%s/live_in.jsonl' > '%s/live_out.jsonl'"
	var root_dir := ProjectSettings.globalize_path(ROOT)
	cmd = cmd % [ProjectSettings.globalize_path(SERVER), root_dir, dir, dir]
	var pid := OS.create_process("/bin/bash", ["-c", cmd])
	while OS.is_process_running(pid):
		await process_frame
	var out: Array = []
	for line: String in FileAccess.get_file_as_string(dir + "/live_out.jsonl").split("\n", false):
		var r: Dictionary = JSON.parse_string(line)["result"]
		var text := str(r["content"][0].get("text", "")).left(300)
		out.append([list[out.size()][0], r.has("isError"), text])
	return out


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("ML %s %s %s" % ["ok" if cond else "FEHLER", name, info.replace("\n", " ")])


func _shot(name: String) -> void:
	await _frames(90)
	root.get_texture().get_image().save_png("res://.tmp/shots/ml_%s.png" % name)
