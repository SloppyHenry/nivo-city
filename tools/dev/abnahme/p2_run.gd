extends RefCounted
## Bridges and tunnels in a window (run by `p2_bruecken_tunnel.gd` once the world stands).

const Y := 12.0

var tree: SceneTree
var root: Window
var bm: Node = null
var roads: BuildRoads = null
var terrain: BuildTerrain = null
var map: MapData = null
var cam: Object = null
var ok := 0
var total := 0
## Guest of a server (p2_gast.gd): the map is already built, only check and drive.
var guest := false


func run(scene_tree: SceneTree, t0: int, dir: String, deck: bool) -> int:
	tree = scene_tree
	root = tree.root
	bm = tree.current_scene.get_node("BuildMode")
	roads = bm.get("roads")
	terrain = bm.get("terrain")
	map = bm.get("map")
	cam = bm.get("cam")
	while not roads.store.is_ready():
		await tree.process_frame
	await idle()
	print("P2 MESSUNG ladezeit_leer_ms=%.0f" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	check("Gelände geladen", terrain.follow.active and not terrain.field.waters.is_empty())
	bm.get("dock").emit_signal("tool_selected", &"street")
	await frames(3)
	roads.bar.select_class("GRID")
	if guest:
		await P2Checks.new(self).run_all()
		P2Portals.new(self).fit()
		await P2Drive.new(self).run_all()
	elif deck:
		await _deck()
	else:
		await _build_all()
		await P2Checks.new(self).run_all()
		await P2Portals.new(self).run_all()
		await P2Kit.new(self).run_all()
		await P2Rules.new(self).run_all()
		await P2Drive.new(self).run_all()
		await _save_and_reload(dir)
	print("P2 ERGEBNIS %d/%d" % [ok, total])
	return 0 if ok == total else 1


func _build_all() -> void:
	await build(Vector2(-400, -50), Vector2(-100, -50), 0, 0, 0)
	await build(Vector2(0, -150), Vector2(0, 150), 0, 0, 0)
	await build(Vector2(-200, 50), Vector2(-60, 50), 0, 8, 0)
	await build(Vector2(-60, 50), Vector2(60, 50), 8, 8, StreetKind.BRIDGE)
	await build(Vector2(60, 50), Vector2(200, 50), 8, 0, 0)
	await build(Vector2(40, -300), Vector2(560, -300), 0, 0, 0)
	await curve(Vector2(120, -60), Vector2(300, -260), Vector2(480, -60), "MAIN")
	check("sieben Straßen gebaut", map.segments.size() == 7, str(map.segments.size()))


## A curve a–c–b of class [param cls] on the terrain (rising, bending tunnel).
func curve(a: Vector2, c: Vector2, b: Vector2, cls: String) -> void:
	var tool: RoadTool = roads.tool
	roads.bar.select_mode(RoadTool.Mode.CURVE)
	roads.bar.select_class(cls)
	await bar_button("Auto")
	tool.lift.offset = 0.0
	tool.lift.start_offset = 0.0
	for q: Vector2 in [a, c]:
		tool.motion(q, false, 300.0, Vector2(640, 400))
		tool.press()
	tool.motion(b, false, 300.0, Vector2(640, 400))
	await frames(2)
	check(
		"Kurve gültig", bool(tool.current.get("valid", false)), tool.label.text.replace("\n", " | ")
	)
	print("P2 LABEL %s" % tool.label.text.replace("\n", " | "))
	tool.press()
	tool.cancel()
	roads.bar.select_mode(RoadTool.Mode.STRAIGHT)
	roads.bar.select_class("GRID")
	await idle()


## Builds a straight street a–b: start and end [param up] m above the terrain (Page Up, with
## Shift for the start), construction kind from the bar ([param kind]).
func build(a: Vector2, b: Vector2, up_a: int, up_b: int, kind: int) -> void:
	var tool: RoadTool = roads.tool
	await bar_button(
		["Auto", "Brücke", "Tunnel"][[0, StreetKind.BRIDGE, StreetKind.TUNNEL].find(kind)]
	)
	tool.lift.offset = 0.0
	tool.lift.start_offset = 0.0
	await key(KEY_PAGEUP, up_b)
	await key(KEY_PAGEUP, up_a, true)
	tool.motion(a, false, 300.0, Vector2(640, 400))
	tool.press()
	tool.motion(b, false, 300.0, Vector2(640, 400))
	await frames(2)
	var valid := bool(tool.current.get("valid", false))
	check("Vorschau gültig %s→%s" % [a, b], valid, tool.label.text.replace("\n", " | "))
	print("P2 LABEL %s" % tool.label.text.replace("\n", " | "))
	tool.press()
	tool.cancel()
	await idle()


func _deck() -> void:
	look(Vector2(-60, 50), 160.0)
	roads.tool.motion(Vector2(-60, 50), false, 300.0, Vector2(640, 400))
	roads.tool.press()
	roads.tool.motion(Vector2(60, 50), false, 300.0, Vector2(640, 400))
	await bar_button("Brücke")
	await key(KEY_PAGEUP, 8)
	await key(KEY_PAGEUP, 8, true)
	var bar: Control = roads.bar
	var inside := root.get_visible_rect().encloses(bar.get_global_rect())
	check("Deck: Straßenleiste im Bild", inside, str(bar.get_global_rect()))
	await shot("deck_leiste")
	roads.tool.cancel()


## Saves, checks the file and reloads the world from it.
func _save_and_reload(dir: String) -> void:
	roads.save()
	await frames(3)
	var back: MapData = MapStore.load_map(dir)
	check("Karte geladen", back != null)
	if back == null:
		return
	var forced := 0
	for s: Dictionary in back.segments:
		forced += 1 if s.get(StreetKind.KEY, "") == "bruecke" else 0
	check("Bauart Brücke gespeichert", forced == 1, str(forced))
	var before := P2Checks.kind_lengths(roads.editor.plan)
	var t0 := Time.get_ticks_usec()
	roads.session.to_game(dir)
	while (
		tree.current_scene == null
		or tree.current_scene.get_node_or_null("BuildMode") == null
		or tree.current_scene.get_node("BuildMode") == bm
	):
		await tree.process_frame
	bm = tree.current_scene.get_node("BuildMode")
	roads = bm.get("roads")
	terrain = bm.get("terrain")
	while not roads.store.is_ready():
		await tree.process_frame
	await idle()
	print("P2 MESSUNG ladezeit_mit_bruecken_ms=%.0f" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	var after := P2Checks.kind_lengths(roads.editor.plan)
	check("Geladen: gleiche Brücken/Tunnel", before == after, "%s / %s" % [before, after])
	cam = bm.get("cam")
	look(Vector2(100, -150), 520.0)
	await shot("geladen_weit")


func check(name: String, cond: bool, info: String = "") -> void:
	total += 1
	if cond:
		ok += 1
	print("P2 %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func frames(n: int) -> void:
	for i: int in n:
		await tree.process_frame


func idle() -> void:
	var n := 0
	while (terrain.is_busy() or terrain.view.is_busy() or roads.editor.is_busy()) and n < 6000:
		await tree.process_frame
		n += 1


func key(code: Key, times: int = 1, shift: bool = false) -> void:
	for i: int in times:
		for down: bool in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = code
			e.keycode = code
			e.pressed = down
			e.shift_pressed = shift
			root.push_input(e)
	await frames(2)


## Presses the street bar button [param text] (as the gamepad does: A on the focus).
func bar_button(text: String) -> void:
	for b: Button in PadMath.focus_list(roads.bar):
		if b.text == text:
			if b.toggle_mode:
				b.button_pressed = b.button_group != null or not b.button_pressed
			b.pressed.emit()
	await frames(2)


func look(p: Vector2, above: float) -> void:
	WasserPfad.look(cam, terrain.field, p, above)


func shot(name: String) -> void:
	await idle()
	await frames(12)
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	var tag := "gast_" if guest else ""
	root.get_texture().get_image().save_png("res://.tmp/shots/p2_%s%s.png" % [tag, name])


## Picture from an extra camera at [param from] looking at [param at] (world points).
func side_shot(from: Vector3, at: Vector3, name: String) -> void:
	var c := Camera3D.new()
	(cam as Node).get_parent().add_child(c)
	c.look_at_from_position(from, at)
	c.far = 4000.0
	c.make_current()
	await shot(name)
	(cam as Camera3D).make_current()
	c.queue_free()
