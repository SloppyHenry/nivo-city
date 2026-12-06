extends SceneTree
## Quitting in the middle of generating and in the middle of the terrain rebuild (worker tasks open). Start:
##   godot --headless --path . --script tools/dev/abnahme/b5_quit_test.gd
## The caller checks the exit code (10 runs in a row). Untyped (--script).


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	var bm: Node = current_scene.get_node("BuildMode")
	var t: Object = bm.get("terrain")
	while not bm.get("roads").store.is_ready():
		await process_frame
	t.set_active(true)
	t.brush.radius = 60.0
	t.motion(Vector2(-100, 100))
	t.press()
	t.release()
	t.generate({"seed": 5, "huegel": 0.7, "berge": 0.7, "taeler": 0.5})
	if OS.get_environment("B5_QUIT_LATE") != "":
		while t.gen.is_running():
			await process_frame
	await process_frame
	print("B5 QUIT gen=%s fein=%s" % [t.gen.is_running(), t.view.is_busy()])
	quit()
