extends SceneTree
## Window run for the live connection of the map server (untyped, through tools/dev/start.gd):
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/map_live_run.gd
## The built server works over stdio in the open editor: it builds the town of
## map_live_town.json (river, bridge, roundabout, districts, shops, stops) while the player
## switches on, pauses, stops and takes back with mouse, keyboard and gamepad
## (map_live_part.gd). Then the saved map is loaded from disk and driven through
## (map_live_drive.gd). NIVO_LIVE_HOLD=<s> instead leaves the empty map to an AI client.
## Output "ML ok|FEHLER <name>"; pictures in res://.tmp/shots/.

const ROOT := "user://karten_live_test"
const ID := "livetest"
const SERVER := "res://native/rust/target/map_mcp/release/nivo-map-mcp"
const TOWN := "res://tools/dev/abnahme/map_live_town.json"

var bm: Node = null
## Start of the picture names; a run with an AI client has its own.
var prefix := "ml"
## Answers of the last [method calls]: [name, failed, text] each.
var out: Array = []
var _ok := 0
var _total := 0


func _initialize() -> void:
	MapLibrary.root = ROOT
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	var map := MapTemplates.create(&"leer", 2, 1, "Livetest")
	MapStore.save_map(map, ROOT + "/" + ID)
	_run()


func _run() -> void:
	await open_map()
	check("aus beim Start", bm.get_node_or_null("MapLive") == null)
	if int(OS.get_environment("NIVO_LIVE_HOLD")) > 0:
		await _hold()
	else:
		await load("res://tools/dev/abnahme/map_live_part.gd").run(self)
	await load("res://tools/dev/abnahme/map_live_drive.gd").run(self)
	MapLibrary.delete_map(ID)
	print("ML ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


## Loads the map from disk into a fresh editor.
func open_map() -> void:
	MapSource.active_dir = ROOT + "/" + ID
	change_scene_to_file("res://src/build/build_world.tscn")
	await frames(300)
	bm = current_scene.get_node_or_null("BuildMode")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)


## An AI client builds; ends with .tmp/live_stop or after the time.
func _hold() -> void:
	prefix = "mlki"
	bm.maps.live.action.emit(&"toggle")
	var until := Time.get_ticks_msec() + int(OS.get_environment("NIVO_LIVE_HOLD")) * 1000
	print("ML bereit")
	var n := 0
	while Time.get_ticks_msec() < until and not FileAccess.file_exists("res://.tmp/live_stop"):
		await create_timer(20.0).timeout
		n += 1
		root.get_texture().get_image().save_png("res://.tmp/shots/mlki_%02d.png" % n)
	bm.roads.save()
	DirAccess.copy_absolute(MapSource.active_dir + "/karte.json", "res://.tmp/ki_karte.json")
	bm.maps.live.action.emit(&"toggle")
	await frames(30)


## The calls of part [param key] of the town, for the open map.
func town(key: String) -> Array:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TOWN))
	return all[key].map(
		func(c: Array) -> Array: return [c[0], (c[1] as Dictionary).merged({"map": "@editor"})]
	)


## Starts tool calls in one server process; the editor goes on. [method finish] waits.
func start(list: Array) -> int:
	var dir := ProjectSettings.globalize_path("res://.tmp")
	var f := FileAccess.open(dir + "/live_in.jsonl", FileAccess.WRITE)
	var hello := {"protocolVersion": "2025-06-18", "clientInfo": {"name": "Testclient"}}
	f.store_line(
		JSON.stringify({"jsonrpc": "2.0", "id": 0, "method": "initialize", "params": hello})
	)
	for i: int in list.size():
		var p := {"name": list[i][0], "arguments": list[i][1]}
		f.store_line(
			JSON.stringify({"jsonrpc": "2.0", "id": i + 1, "method": "tools/call", "params": p})
		)
	f.close()
	var cmd := "'%s' --maps-dir '%s' < '%s/live_in.jsonl' > '%s/live_out.jsonl'"
	var root_dir := ProjectSettings.globalize_path(ROOT)
	cmd = cmd % [ProjectSettings.globalize_path(SERVER), root_dir, dir, dir]
	return OS.create_process("/bin/bash", ["-c", cmd])


func finish(pid: int, list: Array) -> Array:
	while OS.is_process_running(pid):
		await process_frame
	out = []
	var text := FileAccess.get_file_as_string("res://.tmp/live_out.jsonl")
	for line: String in text.split("\n", false).slice(1):
		var r: Dictionary = JSON.parse_string(line)["result"]
		var info := str(r["content"][0].get("text", "")).left(300)
		out.append([list[out.size()][0], r.has("isError"), info])
	return out


func calls(list: Array) -> Array:
	return await finish(start(list), list)


func frames(n: int) -> void:
	for i: int in n:
		await process_frame


func check(name: String, cond: bool, info: Variant = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("ML %s %s %s" % ["ok" if cond else "FEHLER", name, str(info).replace("\n", " ")])


func shot(name: String, wait: int = 60) -> void:
	await frames(wait)
	root.get_texture().get_image().save_png("res://.tmp/shots/%s_%s.png" % [prefix, name])


# --- real input ---------------------------------------------------------------------------


func press(c: Control) -> void:
	if c == null or not c.is_visible_in_tree():
		check("Knopf sichtbar", false, c)
		return
	var p := c.get_global_rect().get_center()
	p *= Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	for step: int in 3:
		var e: InputEventMouse = InputEventMouseMotion.new()
		if step > 0:
			e = InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = step == 1
		e.position = p
		e.global_position = p
		Input.parse_input_event(e)
		await frames(3)


func key(code: Key, shift: bool = false, ctrl: bool = false, hold: int = 3) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		e.pressed = down
		Input.parse_input_event(e)
		await frames(hold if down else 3)


func pad(index: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = index
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(4)
