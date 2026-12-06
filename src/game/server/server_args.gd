class_name ServerArgs
extends RefCounted
## Launch parameters of the dedicated server (after `--`):
## `--server [--port N] [--karte <id>] [--welt <name>] [--max N] [--konten <name>] [--tls]
## [--dienst ws://…] [--fps N]`.

const FLAG := "--server"
const NEONTAL := "neontal"
const DEFAULT_FPS := 30

var port: int = NetworkSettings.DEFAULT_PORT
var map_id: String = NEONTAL
## Name of the world state; the map's name if not given.
var world: String = ""
var max_guests: int = ServerCore.MAX_GUESTS
var tls: bool = false
## Frame rate of the server loop; lower for weak machines (Raspberry Pi 3: 30 or 20).
var fps: int = DEFAULT_FPS
## Name of the accounts file next to the worlds (`<name>.json`).
var accounts: String = "konten"
## Address of the admin service (`ws://127.0.0.1:24562`); "" = built-in accounts.
## The secret comes from the environment (`NPC_DIENST_GEHEIMNIS`), never as a parameter.
var service: String = ""
## Explicitly given parameters (they take precedence over the admin's file).
var given: Dictionary[String, bool] = {}
## "" if the parameters are usable, otherwise the reason.
var error: String = ""


## true if this run of the program is a dedicated server.
static func requested() -> bool:
	return OS.get_cmdline_user_args().has(FLAG)


static func parse(args: PackedStringArray) -> ServerArgs:
	var out := ServerArgs.new()
	var i := 0
	while i < args.size() and out.error.is_empty():
		var key := args[i]
		if key == "--tls":
			out.tls = true
		elif key != FLAG:
			i += 1
			out._take(key, args[i] if i < args.size() else "")
		i += 1
	if out.world.is_empty():
		out.world = out.map_id
	return out


func _take(key: String, value: String) -> void:
	given[key] = true
	match key:
		"--dienst":
			service = value
			var ok := value.begins_with("ws://") or value.begins_with("wss://")
			error = "" if ok else "Ungültige Dienst-Adresse: %s" % value
		"--port":
			port = value.to_int()
			var ok := value.is_valid_int() and port >= 0 and port <= NetworkSettings.MAX_PORT
			error = "" if ok else "Ungültiger Port: %s" % value
		"--karte":
			map_id = value
			error = "" if MapStore.is_valid_name(value) else "Ungültige Karte: %s" % value
		"--welt":
			world = value
			error = "" if MapStore.is_valid_name(value) else "Ungültiger Weltname: %s" % value
		"--max":
			max_guests = value.to_int()
			var ok := value.is_valid_int() and max_guests > 0 and max_guests <= 64
			error = "" if ok else "Ungültige Spielerzahl: %s" % value
		"--fps":
			fps = value.to_int()
			var ok := value.is_valid_int() and fps >= 10 and fps <= 120
			error = "" if ok else "Ungültige Bildrate (10–120): %s" % value
		"--konten":
			accounts = value
			error = "" if MapStore.is_valid_name(value) else "Ungültige Kontendatei: %s" % value
		_:
			error = "Unbekannter Parameter: %s" % key
