extends SceneTree
## Map editor frame: free map area per tool, one screenshot per tool, clipping check.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/ui/ui_editor_flaeche.gd [-- tag:<name>]
## Output "FLAECHE <tool> frei <pct> %" per tool, "FLAECHE ABGESCHNITTEN <node>" for panels
## outside the screen; pictures go to .tmp/shots/editor_<tag>_<w>x<h>_<tool>.png.
## Untyped: with --script the autoloads aren't there yet at compile time.

const STEP := 2.0

var _tag := "jetzt"
var _bad := 0


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("tag:"):
			_tag = a.substr(4)
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(320)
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
	print("FLAECHE ERGEBNIS abgeschnitten=%d" % _bad)
	quit(0 if _bad == 0 else 1)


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
	var size: Vector2i = root.get_window().size
	var path := "res://.tmp/shots/editor_%s_%dx%d_%s.png" % [_tag, size.x, size.y, id]
	root.get_texture().get_image().save_png(path)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
