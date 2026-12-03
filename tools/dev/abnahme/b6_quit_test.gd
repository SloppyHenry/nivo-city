extends SceneTree
## B6: Beenden mitten im Autosave (Worker-Schreibaufgabe offen). Start:
##   godot --headless --path . --script tools/dev/abnahme/b6_quit_test.gd
## Der Aufrufer prüft den Exit-Code (10 Läufe in Folge). Untypisiert (--script).


func _initialize() -> void:
	MapLibrary.root = "user://karten_b6_quit_test"
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	var bm: Node = current_scene.get_node("BuildMode")
	var bridge: Object = bm.get("maps")
	bridge.session.mark_dirty()
	bridge.save_now()
	var auto: Object = bridge.autosave
	print("B6 QUIT task=%s dirty=%s" % [auto.get("_task"), bridge.session.dirty])
	if OS.get_environment("B6_QUIT_LATE") == "":
		await process_frame
		print("B6 QUIT früh task=%s" % auto.get("_task"))
	# Simuliert das Beenden mitten im Schreiben: shutdown wartet genau einmal.
	bridge.shutdown()
	print("B6 QUIT shutdown task=%s" % auto.get("_task"))
	_cleanup()
	quit(0)


func _cleanup() -> void:
	var root := MapLibrary.root
	if not DirAccess.dir_exists_absolute(root):
		return
	for sub: String in DirAccess.get_directories_at(root):
		_remove_dir(root.path_join(sub))
	DirAccess.remove_absolute(root)


func _remove_dir(dir: String) -> void:
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for sub: String in DirAccess.get_directories_at(dir):
		_remove_dir(dir.path_join(sub))
	DirAccess.remove_absolute(dir)
