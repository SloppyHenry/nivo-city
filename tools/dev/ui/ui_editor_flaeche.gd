extends SceneTree
## Map editor frame: free map area per tool, one screenshot per tool, clipping check.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/ui/ui_editor_flaeche.gd [-- tag:<name> size:1600x900 deck]
## size: emulates the canvas of that window (the screen may not fit it); deck: Steam Deck profile.
## Output "FLAECHE <tool> frei <pct> %" per tool, "FLAECHE ABGESCHNITTEN <node>" for panels
## outside the screen; pictures go to .tmp/shots/editor_<tag>_<w>x<h>_<tool>.png.
## Untyped: with --script the autoloads aren't there yet at compile time.

const STEP := 2.0

var _tag := "jetzt"
var _bad := 0
var _fail := 0
var _size := Vector2i.ZERO


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("tag:"):
			_tag = a.substr(4)
		if a == "deck":
			OS.set_environment("SteamDeck", "1")  # forces the Steam Deck profile
			_tag += "_deck"
		if a.begins_with("size:"):
			var wh := a.substr(5).split("x")
			_size = Vector2i(int(wh[0]), int(wh[1]))
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(320)
	if _size != Vector2i.ZERO:
		_emulate(_size)
		await _frames(30)
	var bm: Node = current_scene.get_node_or_null("BuildMode")
	if bm == null:
		print("FLAECHE FEHLER keine BuildMode-Szene")
		quit(1)
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots"))
	var dock: Node = bm.get("dock")
	var ids: Array = []
	for t: Array in dock.get("TOOLS"):
		ids.append(t[0])
	for id: StringName in ids:
		dock.call("set_tool", id)
		dock.emit_signal("tool_selected", id)
		await _frames(20)
		var layer: Node = dock.get_parent()
		print("FLAECHE %s frei %.1f %%" % [id, _free(layer) * 100.0])
		_clipped(layer, id)
		await _shot(id)
	dock.call("set_tool", &"select")
	dock.emit_signal("tool_selected", &"select")
	await _frames(5)
	_sizes(dock)
	await _extras(bm, dock)
	print("FLAECHE ERGEBNIS abgeschnitten=%d fehler=%d" % [_bad, _fail])
	quit(0 if _bad + _fail == 0 else 1)


## The screen may be smaller than [param size]: draws the canvas that window would get
## (640×360 times the integer scale, widened to its aspect) into the current window.
func _emulate(size: Vector2i) -> void:
	var k := floori(minf(size.x / 640.0, size.y / 360.0))
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size = size / maxi(k, 1)


## Share of the screen no visible panel covers (sampled every STEP canvas pixels).
func _free(layer: Node) -> float:
	var rects := _panels(layer)
	var vp: Rect2 = root.get_visible_rect()
	var total := 0
	var free := 0
	var y := STEP * 0.5
	while y < vp.size.y:
		var x := STEP * 0.5
		while x < vp.size.x:
			total += 1
			var hit := false
			for r: Rect2 in rects:
				if r.has_point(Vector2(x, y)):
					hit = true
					break
			if not hit:
				free += 1
			x += STEP
		y += STEP
	return float(free) / float(maxi(total, 1))


## Visible frames on the build layer: panels and the 2D plans.
func _panels(node: Node) -> Array:
	var out: Array = []
	for c: Node in node.get_children():
		if c is CanvasItem and not (c as CanvasItem).is_visible_in_tree():
			continue
		if c is PanelContainer or _is_plan(c):
			out.append((c as Control).get_global_rect())
			continue
		out.append_array(_panels(c))
	return out


func _is_plan(n: Node) -> bool:
	var sc: Script = n.get_script()
	return sc != null and sc.get_global_name() == &"BuildPlan"


func _clipped(layer: Node, id: StringName) -> void:
	var vp: Rect2 = root.get_visible_rect().grow(0.5)
	for r: Rect2 in _panels(layer):
		if r.size.x > 0.0 and not vp.encloses(r):
			_bad += 1
			print("FLAECHE ABGESCHNITTEN %s %s" % [id, r])


func _shot(id: StringName) -> void:
	await _frames(3)
	var size: Vector2i = _size if _size != Vector2i.ZERO else DisplayServer.window_get_size()
	var path := "res://.tmp/shots/editor_%s_%dx%d_%s.png" % [_tag, size.x, size.y, id]
	root.get_texture().get_image().save_png(path)


## Smallest font and smallest button of the frame in canvas pixels (frame scale included).
func _sizes(dock: Node) -> void:
	var k: float = dock.get("ui_scale")
	var font := 99
	var side := 99.0
	for n: Node in dock.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree():
			continue
		if c is Label or c is Button:
			font = mini(font, c.get_theme_font_size("font_size"))
		if c is Button:
			side = minf(side, minf(c.size.x, c.size.y))
	print(
		"FLAECHE KLEINSTE Schrift %.1f px, Knopf %.1f px (Rahmen x%.2f)" % [font * k, side * k, k]
	)


## Real input: click a house (properties open), Esc (closed), U (overview map),
## F3 (frame rate), the "Karte" menu.
func _extras(bm: Node, dock: Node) -> void:
	var houses: Object = bm.get("houses")
	var cam: Object = bm.get("cam")
	var spot := Vector2.INF
	for p: Object in houses.get("cells").call("houses_near", cam.get("target"), 300.0):
		if p.footprint.size() >= 3:
			spot = BuildingOverrides.centroid_of(p.footprint)
			break
	if spot != Vector2.INF:
		cam.call("jump_to", spot, 120.0)
		await _frames(10)
		var sv: SubViewport = bm.get("_sv")
		var k: Vector2 = root.get_visible_rect().size / Vector2(sv.size)
		var h: float = bm.get("terrain").get("field").call("height_at", spot.x, spot.y)
		await _click(cam.call("unproject_position", Vector3(spot.x, h, spot.y)) * k)
	_expect("Klick auf Haus öffnet Eigenschaften", dock.get("props").visible)
	await _shot(&"auswahl")
	await _key(KEY_ESCAPE)
	_expect("Esc schließt Eigenschaften", not dock.get("props").visible)
	await _key(KEY_U)
	_expect("U zeigt Übersichtskarte", dock.get("minimap").visible)
	await _key(KEY_F3)
	await _frames(10)
	_expect("F3 zeigt FPS", dock.find_child("Debug", true, false).visible)
	await _key(KEY_2)
	_expect("Taste 2 wählt Straßen", dock.call("current_tool") == &"street")
	await _shot(&"uebersicht_f3")
	var menu: MenuButton = dock.find_child("KarteMenue", true, false)
	menu.show_popup()
	await _shot(&"kartenmenue")
	menu.get_popup().hide()


func _expect(name: String, cond: bool) -> void:
	if not cond:
		_fail += 1
	print("FLAECHE %s %s" % ["ok" if cond else "FEHLER", name])


## [param pos] in canvas pixels; sent in window pixels like a real mouse.
func _click(pos: Vector2) -> void:
	var w := pos * Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	var mm := InputEventMouseMotion.new()
	mm.position = w
	mm.global_position = w
	Input.parse_input_event(mm)
	await _frames(3)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = w
		e.global_position = w
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)
	await _frames(5)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		root.push_input(e)
	await _frames(3)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
