extends SceneTree
## Endurance run for jams a player gets to see, in the real server city without a window. Cars
## nobody sees jump as in the game. Prints how many cars stand for long, in all and in sight.
##   godot --headless --path . -s res://tools/dev/messung/jam_player.gd [-- minuten=60 start=0
##       karte=<folder with karte.json> spieler=arena|kreuzung|fahrt art=spiel|server]
## start = seconds the lights run ahead (another course); server = like a dedicated server.


func _process(_delta: float) -> bool:
	var args := {"minuten": "60", "start": "0", "karte": "", "spieler": "kreuzung", "art": "spiel"}
	for arg: String in OS.get_cmdline_user_args():
		if arg.contains("="):
			args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	# At run time, else the autoloads are missing (like tests/test_runner.gd).
	var script: GDScript = load("res://tools/dev/messung/jam_player_run.gd")
	if script != null and script.can_instantiate():
		script.new().call(&"run", root, args)
	quit()
	return true
