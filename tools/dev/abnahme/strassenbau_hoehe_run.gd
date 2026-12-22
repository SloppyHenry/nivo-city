extends RefCounted
## Street heights in a window (run by `strassenbau_hoehe.gd` once the world stands).

var tree: SceneTree
var root: Window
var bm: Node = null
var roads: BuildRoads = null
var terrain: BuildTerrain = null
var cam: Object = null
var ok := 0
var total := 0


func run(scene_tree: SceneTree) -> int:
	tree = scene_tree
	root = tree.root
	bm = tree.current_scene.get_node("BuildMode")
	roads = bm.get("roads")
	terrain = bm.get("terrain")
	cam = bm.get("cam")
	while not roads.store.is_ready():
		await tree.process_frame
	await idle()
	bm.get("dock").emit_signal("tool_selected", &"street")
	await frames(3)
	roads.bar.select_class("GRID")
	await shot("leiste")
	await _bridge()
	roads.bar.select_mode(RoadTool.Mode.GRID)
	await shot("leiste_raster")
	roads.bar.select_mode(RoadTool.Mode.STRAIGHT)
	await _tunnel()
	await _short_way_up()
	await _back_at_ground()
	await _above_the_tunnel()
	await _outlines()
	await _demolish()
	print("SH ERGEBNIS %d/%d" % [ok, total])
	return 0 if ok == total else 1


## Bridge: ground, Page Up to +10 m, two points up there, back down: ramp, bridge, ramp.
func _bridge() -> void:
	var before := _segs()
	await chain([Vector2(-160, 220), Vector2(0, 220), Vector2(160, 220), Vector2(320, 220)], 5)
	check("Brückenrampe: drei Stücke", _segs() - before == 3, str(_segs() - before))
	var kinds := P2Checks.kind_lengths(roads.editor.plan)
	check("Brücke entstanden", float(kinds[StreetKind.BRIDGE]) > 40.0, str(kinds))
	await side_shot(Vector3(-190, 38, 290), Vector3(-20, 14, 220), "brueckenrampe")


## Tunnel: ground, Page Down to −10 m, two points down there, back up: portal at the cut.
func _tunnel() -> void:
	var before := _segs()
	await chain([Vector2(-160, 380), Vector2(0, 380), Vector2(160, 380), Vector2(320, 380)], -5)
	check("Tunnelrampe: drei Stücke", _segs() - before == 3, str(_segs() - before))
	var kinds := P2Checks.kind_lengths(roads.editor.plan)
	check("Tunnel entstanden", float(kinds[StreetKind.TUNNEL]) > 40.0, str(kinds))
	await side_shot(Vector3(-125, 21, 392), Vector3(-70, 7, 380), "tunnelportal")


## From the tunnel at −10 m to ground level in 60 m: too steep, but the preview has to show
## (underground view) and the label has to say what is missing.
func _short_way_up() -> void:
	var tool: RoadTool = roads.tool
	look(Vector2(20, 410), 200.0)
	await key(KEY_PAGEDOWN, 5)
	await move(Vector2(0, 380))
	tool.press()
	await key(KEY_PAGEUP, 5)
	await move(Vector2(40, 430))
	check("zu kurze Rampe ungültig", not bool(tool.current.get("valid", true)))
	check("Grund genannt", tool.label.text.contains("Rampe zu kurz"), tool.label.text)
	check("Vorschau unter Gelände sichtbar", roads.bar.kind_row.is_underground())
	await shot("rampe_zu_kurz")
	tool.cancel()


## Bug: after building below ground and back at height 0 the preview of a new street
## must show at the pointer, at ground level, valid, with the normal view.
func _back_at_ground() -> void:
	var tool: RoadTool = roads.tool
	check("Höhe wieder Boden", absf(tool.lift.offset) < 0.01, str(tool.lift.offset))
	await move(Vector2(-160, 470))
	tool.press()
	await move(Vector2(0, 470))
	var ghost: Node = tool.preview.get_child(0)
	check("Vorschau sichtbar", ghost.get_child_count() > 0, str(ghost.get_child_count()))
	check("Vorschau gültig", bool(tool.current.get("valid", false)), tool.label.text)
	var lines: Array = tool.current.get("lines", [])
	var ys: PackedFloat32Array = (
		(lines[0] as Dictionary).get("ys", PackedFloat32Array([0.0]))
		if not lines.is_empty()
		else PackedFloat32Array([99.0])
	)
	check("am Boden", absf(ys[0]) < 0.5 and absf(ys[ys.size() - 1]) < 0.5, str(ys))
	await frames(2)
	check("normale Ansicht", not roads.bar.kind_row.is_underground())
	look(Vector2(-80, 470), 200.0)
	await shot("zurueck_am_boden")
	tool.cancel()


## At ground level a street starting right above the tunnel stays up and leaves it whole.
func _above_the_tunnel() -> void:
	var tool: RoadTool = roads.tool
	var before := _segs()
	look(Vector2(100, 420), 200.0)
	await move(Vector2(100, 381))
	tool.press()
	await move(Vector2(100, 460))
	var ys: PackedFloat32Array = tool.current["lines"][0]["ys"]
	check("über dem Tunnel am Boden", absf(ys[0]) < 0.1, "%.2f" % ys[0])
	check("normale Ansicht über dem Tunnel", not roads.bar.kind_row.is_underground())
	tool.press()
	await idle()
	tool.cancel()
	check("Tunnel ungeteilt", _segs() == before + 1, "%d -> %d" % [before, _segs()])
	var top := -INF
	for r: StreetPlanData.Poly in roads.editor.plan.roads:
		if r.seg == _segs() - 1:
			top = r.points[0].y - terrain.field.height_at(r.points[0].x, r.points[0].z)
	check("gebaut am Boden", absf(top) < 0.5, "%.2f" % top)
	await shot("ueber_tunnel")
	await frames(240)
	await shot("ueber_tunnel_spaeter")


## Outline, brush ring and ghost house stand on the raised terrain.
func _outlines() -> void:
	var p: HousePreview = bm.get("houses").get("preview")
	var c := Vector2(-190, 290)
	look(c + Vector2(20, 20), 200.0)
	p.show_outline(
		PackedVector2Array([c, c + Vector2(50, 0), c + Vector2(50, 40), c + Vector2(0, 40)])
	)
	p.show_ghost(str(BuildingMeta.keys()[0]), c + Vector2(80, 20), 0.0, true)
	await shot("umriss_block")
	p.show_circle(c, 20.0)
	await shot("umriss_pinsel")
	p.clear()


## Central demolish: a click on the bridge removes that street.
func _demolish() -> void:
	bm.get("dock").emit_signal("tool_selected", &"demolish")
	await frames(3)
	var house: HouseTool = bm.get("houses").get("house")
	var before := _segs()
	look(Vector2(80, 380), 260.0)
	house.motion(Vector2(80, 381), false, Vector2(640, 400))
	await shot("abriss_tunnel")
	look(Vector2(80, 220), 260.0)
	house.motion(Vector2(80, 221), false, Vector2(640, 400))
	await shot("abriss_vorschau")
	house.press()
	house.release()
	await idle()
	check("zentral abgerissen", _segs() == before - 1, "%d -> %d" % [before, _segs()])
	bm.get("dock").emit_signal("tool_selected", &"street")
	await frames(3)


## Clicks [param pts] in a chain: the first at ground level, then [param steps] Page Up
## (negative: Page Down), the middle points up there, before the last one back to ground.
func chain(pts: Array[Vector2], steps: int) -> void:
	var tool: RoadTool = roads.tool
	var code := KEY_PAGEUP if steps > 0 else KEY_PAGEDOWN
	var back := KEY_PAGEDOWN if steps > 0 else KEY_PAGEUP
	look(pts[1].lerp(pts[2], 0.5), 300.0)
	await move(pts[0])
	tool.press()
	await key(code, absi(steps))
	for i: int in range(1, pts.size()):
		if i == pts.size() - 1:
			await key(back, absi(steps))
		await move(pts[i])
		var text := tool.label.text.replace("\n", " | ")
		check("Punkt %d gültig" % i, bool(tool.current.get("valid", false)), text)
		print("SH LABEL %s" % text)
		if i == 2:
			var ys: PackedFloat32Array = tool.current["lines"][0]["ys"]
			var mid := ys[ys.size() / 2]
			check("bleibt auf der Höhe", absf(mid - ys[0]) < 0.1, "%.2f / %.2f" % [mid, ys[0]])
		if i == 1 and steps < 0:
			await frames(2)
			check("Untergrundansicht automatisch", roads.bar.kind_row.is_underground())
			await shot("tunnel_vorschau")
		tool.press()
		await idle()
	tool.cancel()


func _segs() -> int:
	return (bm.get("map") as MapData).segments.size()


func check(name: String, cond: bool, info: String = "") -> void:
	total += 1
	if cond:
		ok += 1
	print("SH %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func move(p: Vector2) -> void:
	roads.tool.motion(p, false, 300.0, Vector2(640, 400))
	await frames(2)


func frames(n: int) -> void:
	for i: int in n:
		await tree.process_frame


func idle() -> void:
	var n := 0
	while (terrain.is_busy() or terrain.view.is_busy() or roads.editor.is_busy()) and n < 6000:
		await tree.process_frame
		n += 1


func key(code: Key, times: int = 1) -> void:
	for i: int in times:
		for down: bool in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = code
			e.keycode = code
			e.pressed = down
			root.push_input(e)
	await frames(2)


func look(p: Vector2, above: float) -> void:
	WasserPfad.look(cam, terrain.field, p, above)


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


func shot(name: String) -> void:
	await idle()
	await frames(12)
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	root.get_texture().get_image().save_png("res://.tmp/shots/sh_%s.png" % name)
