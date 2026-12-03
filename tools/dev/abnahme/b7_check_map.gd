extends SceneTree
## B7: „Spielbereit?“-Befunde und Steigungen einer Karte ausgeben.
##   godot --headless --path . -s tools/dev/abnahme/b7_check_map.gd [-- dir:<Ordner>]


func _initialize() -> void:
	var dir := MapSource.NEONTAL_DIR
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("dir:"):
			dir = arg.substr(4)
	var map := MapStore.load_map(dir)
	if map == null:
		print("B7 CHECK Karte nicht ladbar: ", MapStore.last_errors)
		quit(1)
		return
	var list := MapCheck.run(map, 3000)
	print("B7 CHECK %s: %d Befunde" % [dir, list.size()])
	for e: Dictionary in list:
		print("  [%s] %s %s" % [e["severity"], e["text"], e["where"]])
	quit(0)
