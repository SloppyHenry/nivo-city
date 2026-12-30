class_name DedicatedServer
extends Node
## Server without graphics (`godot --headless --path . -- --server …`): loads and validates the
## map, simulates traffic and people ([ServerCity]), renders nothing and keeps the world
## state itself through [GameHost]. With `--dienst` it couples to the
## server admin service ([ServiceBridge]).

const SCENE := "res://src/game/server/dedicated_server.tscn"
## If this file still exists at startup, the last run didn't end cleanly.
const RUNNING_FLAG := "user://server/laeuft"
const SECRET_ENV := "NPC_DIENST_GEHEIMNIS"

var host: GameHost


func _ready() -> void:
	var args := ServerArgs.parse(OS.get_cmdline_user_args())
	Engine.max_fps = args.fps
	if args.error.is_empty() and not args.service.is_empty():
		ServerSettingsFile.apply_start(ServerSettingsFile.read(), args)
	var problem := args.error if not args.error.is_empty() else _start(args)
	if problem.is_empty():
		return
	printerr("SERVER Fehler: %s" % problem)
	get_tree().quit(1)


## "" if the server runs, otherwise the reason.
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
	ref["format"] = MapFeatures.needs_of(map)  # what the map needs
	ref["kann"] = MapFeatures.capability()  # what this server understands
	host.load_world(args.world, ref, ServerSpawn.of_all(map), map.environment)
	host.share_map(dir)
	host.accounts_name = args.accounts
	var problem := _couple(args)
	if not problem.is_empty():
		return problem
	var err := host.listen(args.port, args.tls, args.max_guests)
	if err != OK:
		return "Port %d nicht belegbar: %s" % [args.port, error_string(err)]
	_log_players()
	add_child(host)
	_build_city(dir)
	host.save_world()
	var info := [host.port(), map.map_name, args.world, "an" if args.tls else "aus"]
	print("SERVER bereit: Port %d, Karte %s, Welt %s, TLS %s" % info)
	return ""


## With `--dienst`: coupling, crash marker and restart on request of the admin service.
func _couple(args: ServerArgs) -> String:
	if args.service.is_empty():
		return ""
	var secret := OS.get_environment(SECRET_ENV)
	if secret.length() < 32:
		return "%s fehlt oder ist kürzer als 32 Zeichen" % SECRET_ENV
	var bridge := ServiceBridge.new(host, args.service, secret)
	FernOrigin.secret = secret
	bridge.map_id = args.map_id
	if FileAccess.file_exists(RUNNING_FLAG):
		bridge.startup_note = "Der letzte Lauf des Spielservers endete unerwartet (Absturz oder Abbruch)."
	DirAccess.make_dir_recursive_absolute(RUNNING_FLAG.get_base_dir())
	FileAccess.open(RUNNING_FLAG, FileAccess.WRITE)
	bridge.restart_requested.connect(_restart)
	host.service = bridge
	print("SERVER Verwaltung: %s" % args.service)
	return ""


## The server simulates streets, traffic and people itself; the guests only display them.
func _build_city(dir: String) -> void:
	var city := ServerCity.new()
	city.name = "ServerCity"
	add_child(city)
	city.build(dir, host.clock_seconds)
	host.share_traffic(city.life)
	host.share_streets(city.streets.graph, city.streets.plan)
	BoatDesk.share(host.server_core(), MapSource.map_for(MapSource.LEGACY_PLAN), city.life)


func _log_players() -> void:
	host.player_joined.connect(func(id: String) -> void: print("SERVER Beitritt: %s" % id))
	host.player_left.connect(
		func(id: String, why: String) -> void: print("SERVER Verlassen: %s (%s)" % [id, why])
	)


func _restart() -> void:
	print("SERVER Neustart auf Wunsch der Verwaltung")
	host.close("Der Server startet neu")
	get_tree().quit(0)


func _exit_tree() -> void:
	DirAccess.remove_absolute(RUNNING_FLAG)
