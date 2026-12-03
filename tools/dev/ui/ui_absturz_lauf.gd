extends SceneTree
## Hilfslauf für den Absturztest: startet die Spielwelt auf Neontal und speichert danach
## in kurzen Abständen immer wieder (Platz 1 und Schnellspeicher), bis der Prozess beendet wird.
##   godot --path . --audio-driver Dummy --script tools/dev/ui/ui_absturz_lauf.gd -- laden|speichern

var _mode := "laden"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_mode = args[0] if args.size() > 0 else "laden"
	SaveGame.root = "user://spielstaende_absturz"
	GameContext.reset()
	MapSource.active_dir = ""
	GameContext.play_only = true
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	for i: int in 3000:
		await process_frame
		if current_scene != null and current_scene.has_node("BuildMode"):
			var bm: Node = current_scene.get_node("BuildMode")
			if bm.get("game") != null and bm.get("mode") == 1:
				break
	print("WELT BEREIT")
	var game: Node = current_scene.get_node("BuildMode").get("game")
	var n := 0
	while true:
		game.call("save", "platz1" if n % 2 == 0 else "schnell")
		n += 1
		await process_frame
