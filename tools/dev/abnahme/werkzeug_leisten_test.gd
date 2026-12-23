extends SceneTree
## Layout of the map editor frame for every tool at 1280x720, 1280x800 and 1920x1080: the
## context bar must leave the tool rail (with the bin), the top bar and the status line
## free and stay on the screen. Pictures into .tmp/shots/<prefix>_<size>_<tool>.png.
##   godot --path . --script tools/dev/start.gd -- \
##     res://tools/dev/abnahme/werkzeug_leisten_test.gd [prefix] [WxH …]
## Steam Deck profile: SteamDeck=1. Output "LEISTEN ok|FEHLER <Name>", final line
## "LEISTEN ERGEBNIS n/m". Untyped (--script).

const SIZES := ["1280x720", "1280x800", "1920x1080"]

var _bm: Node = null
var _dock: Control = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(240)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	_dock = _bm.get("dock")
	TestKarte.setup(_bm, "leisten")
	var args := OS.get_cmdline_user_args().slice(1)
	var prefix: String = args[0] if not args.is_empty() else "leisten"
	var sizes: Array = args.slice(1) if args.size() > 1 else SIZES
	for s: String in sizes:
		var want := Vector2i(int(s.get_slice("x", 0)), int(s.get_slice("x", 1)))
		# A desktop panel would shorten a window as large as the screen.
		var full := want == DisplayServer.screen_get_size()
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED
		)
		await _frames(10)
		if not full:
			DisplayServer.window_set_size(want)
		await _frames(30)
		var got := DisplayServer.window_get_size()
		_check("Fenster %s" % s, got == want, str(got))
		for t: Array in BuildDock.TOOLS:
			await _tool(str(t[0]), "%s_%s_%s" % [prefix, s, t[0]])
	TestKarte.cleanup()
	print("LEISTEN ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _tool(id: String, shot: String) -> void:
	(_dock.get_tool_button(StringName(id)) as Button).pressed.emit()
	await _frames(12)
	var root_rect := root.get_visible_rect()
	var rail := (_dock.find_child("Schiene", true, false) as Control).get_global_rect()
	var top := (_dock.find_child("LeisteOben", true, false) as Control).get_global_rect()
	var line := (_dock.find_child("Statuszeile", true, false) as Control).get_global_rect()
	_check(shot + " Hinweis passt", root_rect.encloses(line), str(line))
	_check(shot + " Schiene frei", not rail.intersects(top) and not rail.intersects(line))
	var ctx: Control = _dock.get("context")
	if ctx.visible:
		var r := ctx.get_global_rect()
		var free := not (r.intersects(rail) or r.intersects(line) or r.intersects(top))
		_check(shot + " Leiste frei", free, "%s Schiene %s" % [r, rail])
		_check(shot + " im Bild", root_rect.encloses(r), str(r))
	root.get_texture().get_image().save_png("res://.tmp/shots/%s.png" % shot)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("LEISTEN %s %s %s" % ["ok" if cond else "FEHLER", name, info])
