extends SceneTree
## One of the two games of `kino_zwei.sh`:
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/kino/kino_zwei_gast.gd --port N --name Anna


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	MapLibrary.root = "user://karten_e2e"
	SaveGame.root = "user://spielstaende_e2e"
	AvatarStore.path = "user://avatar_e2e.json"
	var run := (load("res://tools/dev/kino/kino_zwei_lauf.gd") as GDScript).new() as Node
	root.add_child(run)
	var name := args[4]
	var port := int(args[2])
	var account: Dictionary = await (
		(load("res://tools/dev/abnahme/e2e_konto_netz.gd") as GDScript)
		. call(&"account", root, "ws://127.0.0.1:%d" % port, name)
	)
	GameContext.net_mode = GameContext.Net.JOIN
	GameContext.net_name = name
	GameContext.net_address = "127.0.0.1"
	GameContext.net_port = port
	GameContext.net_account = account
	SaveLauncher.begin("user://karten_e2e/kino_probe")
	await run.call(&"start_as", name)
	quit()
