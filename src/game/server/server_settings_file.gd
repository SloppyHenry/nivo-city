class_name ServerSettingsFile
extends RefCounted
## Einstellungen aus der Server-Verwaltung: Die Datei `user://server/einstellungen.json`
## schreibt der Dienst; beim Start gelten Port, Höchstzahl und Karte daraus, wenn sie nicht
## als Parameter kamen. Sofort-Werte kommen zusätzlich über die Kopplung ([method apply_live]).

const FILE := "user://server/einstellungen.json"


static func read(path: String = FILE) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


## Startwerte übernehmen, soweit [param args] sie nicht selbst setzt.
static func apply_start(values: Dictionary, args: ServerArgs) -> void:
	var port := int(values.get("port", 0))
	if not args.given.has("--port") and port >= 1024 and port <= NetworkSettings.MAX_PORT:
		args.port = port
	var count := int(values.get("max_spieler", 0))
	if not args.given.has("--max") and count > 0 and count <= 64:
		args.max_guests = count
	var map_id := str(values.get("karte", ""))
	if not args.given.has("--karte") and MapStore.is_valid_name(map_id):
		args.map_id = map_id
		if not args.given.has("--welt"):
			args.world = map_id


## Werte, die sofort wirken: Höchstzahl, Passwort, Chat, Angaben in der Auskunft.
static func apply_live(values: Dictionary, host: GameHost) -> void:
	var hub := host.server_hub()
	var count := int(values.get("max_spieler", 0))
	if count > 0 and count <= 64:
		host.server_core().max_guests = count
	hub.join_password = str(values.get("beitritt_passwort", ""))
	hub.chat.enabled = bool(values.get("chat", true))
	hub.info_extra = {
		"server_name": str(values.get("name", "")).left(40),
		"konten_url": str(values.get("konten_url", "")).left(200),
		"koordinator": str(values.get("koordinator", "")).left(200),
		"konten_ziel": str(values.get("konten_ziel", "")).left(200),
		"passwort": int(not hub.join_password.is_empty()),
		"max": host.server_core().max_guests,
	}
