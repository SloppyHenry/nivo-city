class_name DedicatedServer
extends Node
## Server ohne Spielwelt (`godot --headless --path . -- --server …`): lädt und prüft die
## Karte, rendert nichts und führt über [GameHost] den Weltstand selbst.

const SCENE := "res://src/game/server/dedicated_server.tscn"
## Bildrate der Serverschleife.
const FPS := 60

var host: GameHost


func _ready() -> void:
	Engine.max_fps = FPS
	var args := ServerArgs.parse(OS.get_cmdline_user_args())
	var problem := args.error if not args.error.is_empty() else _start(args)
	if problem.is_empty():
		return
	printerr("SERVER Fehler: %s" % problem)
	get_tree().quit(1)


## "" wenn der Server läuft, sonst der Grund.
func _start(args: ServerArgs) -> String:
	var neontal := args.map_id == ServerArgs.NEONTAL
	var dir := MapSource.NEONTAL_DIR if neontal else MapLibrary.user_dir(args.map_id)
	var map := MapStore.load_map(dir)
	if map == null:
		return "Karte „%s“ nicht ladbar: %s" % [args.map_id, "; ".join(MapStore.last_errors)]
	host = GameHost.new()
	host.name = "GameHost"
	host.setup(null)
	var ref := SaveGame.map_ref("" if neontal else dir, map.map_name)
	host.load_world(args.world, ref, ServerSpawn.of(map))
	host.share_map(dir)
	host.accounts_name = args.accounts
	var err := host.listen(args.port, args.tls, args.max_guests)
	if err != OK:
		return "Port %d nicht belegbar: %s" % [args.port, error_string(err)]
	host.player_joined.connect(func(id: String) -> void: print("SERVER Beitritt: %s" % id))
	host.player_left.connect(
		func(id: String, why: String) -> void: print("SERVER Verlassen: %s (%s)" % [id, why])
	)
	add_child(host)
	host.save_world()
	var info := [host.port(), map.map_name, args.world, "an" if args.tls else "aus"]
	print("SERVER bereit: Port %d, Karte %s, Welt %s, TLS %s" % info)
	return ""
