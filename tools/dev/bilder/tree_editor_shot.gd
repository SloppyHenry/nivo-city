extends SceneTree
## Tree cards of the map editor: green tool, one tree, two of its versions. Needs a window.
## Writes `.tmp/shots/editor_baum_<n>.png`.
##   godot --path . --resolution 1920x1080 --script tools/dev/start.gd \
##     -- res://tools/dev/bilder/tree_editor_shot.gd
## Dynamically typed (autoloads).

const DIR := "res://.tmp/shots"
const CLICKS: Array[String] = ["Plattenbaum", "Neon-Laub", "Rosa", "Palme hoch"]


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)  # screen may be off
	DirAccess.make_dir_recursive_absolute(DIR)
	change_scene_to_file("res://src/build/build_world.tscn")
	_run.call_deferred()


func _run() -> void:
	for i: int in 320:
		await process_frame
	var dock: Node = current_scene.get_node("BuildMode").get("dock")
	dock.call("set_tool", &"green")
	dock.emit_signal("tool_selected", &"green")
	dock.get("context").call("_on_kind", "Bäume")
	await _shot(0)
	for i: int in CLICKS.size():
		var hit := false
		for b: Node in (dock.get("context") as Node).find_children("*", "Button", true, false):
			if (b as Button).tooltip_text == CLICKS[i] and not hit:
				hit = true
				(b as Button).pressed.emit()
		print("EDITOR %s %s" % [CLICKS[i], "ok" if hit else "FEHLT"])
		await _shot(i + 1)
	quit()


func _shot(n: int) -> void:
	for i: int in 25:
		await process_frame
	root.get_texture().get_image().save_png("%s/editor_baum_%d.png" % [DIR, n])
