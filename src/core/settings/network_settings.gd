class_name NetworkSettings
extends RefCounted
## Netz-Optionen (Sektion „network“). Reine Daten, keine Verbindungen.

const SECTION: String = "network"

const DEFAULT_NAME: String = "Gast"
const DEFAULT_ADDRESS: String = "127.0.0.1"
const DEFAULT_PORT: int = 24560
const MIN_PORT: int = 1024
const MAX_PORT: int = 65535
const MAX_ADDRESS: int = 255
## Serverliste (Koordinator auf nivo-game.de); "" = keine öffentliche Liste, nur eigene Adressen.
const DEFAULT_DIRECTORY: String = "https://nivo-game.de"

## Name in der Mehrspielerrunde; geprüft wird er mit [PlayerName].
var player_name: String = DEFAULT_NAME

## Adresse der Serverliste (`http(s)://…`), siehe [ServerDirectory].
var directory_url: String = DEFAULT_DIRECTORY

## Server-Codes immer übers Relay verbinden: der Betreiber sieht die eigene IP dann nicht
## (docs/server/RELAY.md §7).
var relay_only: bool = false

var _address: String = DEFAULT_ADDRESS
var _port: int = DEFAULT_PORT

## Zieladresse beim Beitreten; leer ergibt den Standard.
var address: String:
	get:
		return _address
	set(value):
		var text := value.strip_edges().left(MAX_ADDRESS)
		_address = DEFAULT_ADDRESS if text.is_empty() else text

## Port beim Hosten und Beitreten.
var port: int:
	get:
		return _port
	set(value):
		_port = clampi(value, MIN_PORT, MAX_PORT)


func write_to(cfg: ConfigFile) -> void:
	cfg.set_value(SECTION, "player_name", player_name)
	cfg.set_value(SECTION, "address", address)
	cfg.set_value(SECTION, "port", port)
	cfg.set_value(SECTION, "directory_url", directory_url)
	cfg.set_value(SECTION, "relay_only", relay_only)


## Liest die Werte. Fehlende oder falsch typisierte Werte ergeben den Default.
func read_from(cfg: ConfigFile) -> void:
	var name: Variant = cfg.get_value(SECTION, "player_name", DEFAULT_NAME)
	player_name = name if name is String else DEFAULT_NAME
	var target: Variant = cfg.get_value(SECTION, "address", DEFAULT_ADDRESS)
	address = target if target is String else DEFAULT_ADDRESS
	port = ConfigReader.read_int(cfg, SECTION, "port", DEFAULT_PORT)
	var url: Variant = cfg.get_value(SECTION, "directory_url", DEFAULT_DIRECTORY)
	directory_url = ServerDirectory.clean_url(url) if url is String else DEFAULT_DIRECTORY
	var relay: Variant = cfg.get_value(SECTION, "relay_only", false)
	relay_only = relay if relay is bool else false
