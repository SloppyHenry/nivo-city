extends SceneTree
## Cards of the map editor for parking gear, lamps and signs, fences. Needs a window.
## Writes `.tmp/shots/editor_aussen_<n>.png`.
##   godot --path . --resolution 1920x1080 --script tools/dev/start.gd \
##     -- res://tools/dev/bilder/outdoor_editor_shot.gd
## Dynamically typed (autoloads).

const DIR := "res://.tmp/shots"
const TABS: Array[String] = ["Parken", "Laternen & Schilder", "Zäune & Garten", "Deko"]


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
	for i: int in TABS.size():
		dock.get("context").call("_on_kind", TABS[i])
		for wait: int in 25:
			await process_frame
		var path := "%s/editor_aussen_%d.png" % [DIR, i]
		root.get_texture().get_image().save_png(path)
		print("EDITOR %s %s" % [TABS[i], path])
	quit()
