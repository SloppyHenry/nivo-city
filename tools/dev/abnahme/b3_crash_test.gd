extends SceneTree
## B3: Beenden mitten im Neubau und mehrfaches Umschalten Bauen/Spielen; Absturztest.
## godot --path . --script tools/dev/abnahme/b3_crash_test.gd -- <modus>   (modus: quit | switch)
## Ausgabe "B3 CRASH ok"; ein Absturz zeigt sich am Exit-Code. Braucht ein Fenster.


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 120:
		await process_frame
	var mode := "quit"
	for a: String in OS.get_cmdline_user_args():
		mode = a
	var bm: Node = current_scene.get_node("BuildMode")
	var roads: Object = bm.get("roads")
	while not roads.store.is_ready():
		await process_frame
	var n := 0
	for i: int in 3:
		var y := float(-60 + i * 24)
		roads.editor.apply(
			"t",
			func() -> Dictionary:
				return RoadEdit.add_polyline(
					bm.get("map"), PackedVector2Array([Vector2(-50, y), Vector2(80, y + 3)]), "GRID"
				)
		)
		n += 1
		if mode == "switch":
			await process_frame
			bm.call("enter_play")
			await process_frame
			bm.call("enter_build")
			await process_frame
	print("B3 CRASH ok ", mode, " ", n)
	quit()
