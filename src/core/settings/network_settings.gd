class_name NetworkSettings
extends RefCounted
## Netz-Optionen (Sektion „network“). Reine Daten, keine Verbindungen.

const SECTION: String = "network"

const DEFAULT_NAME: String = "Gast"
const DEFAULT_ADDRESS: String = "127.0.0.1"
const DEFAULT_PORT: int = 24560
const DEFAULT_TLS: bool = false
const MIN_PORT: int = 1024
const MAX_PORT: int = 65535
const MAX_ADDRESS: int = 255

## Name in der Mehrspielerrunde; geprüft wird er mit [PlayerName].
var player_name: String = DEFAULT_NAME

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

## Verschlüsselt verbinden.
var tls: bool = DEFAULT_TLS


func write_to(cfg: ConfigFile) -> void:
	cfg.set_value(SECTION, "player_name", player_name)
	cfg.set_value(SECTION, "address", address)
	cfg.set_value(SECTION, "port", port)
	cfg.set_value(SECTION, "tls", tls)


## Liest die Werte. Fehlende oder falsch typisierte Werte ergeben den Default.
func read_from(cfg: ConfigFile) -> void:
	var name: Variant = cfg.get_value(SECTION, "player_name", DEFAULT_NAME)
	player_name = name if name is String else DEFAULT_NAME
	var target: Variant = cfg.get_value(SECTION, "address", DEFAULT_ADDRESS)
	address = target if target is String else DEFAULT_ADDRESS
	port = ConfigReader.read_int(cfg, SECTION, "port", DEFAULT_PORT)
	tls = ConfigReader.read_bool(cfg, SECTION, "tls", DEFAULT_TLS)
