class_name ServerSettingsFile
extends RefCounted
## Settings from the server admin service: the service writes the file
## `user://server/einstellungen.json`; at startup port, maximum and map from it apply unless they
## came as parameters. Live values also come through the coupling ([method apply_live]).

const FILE := "user://server/einstellungen.json"
## Upper limit for the admin's AI car count (also in the admin service).
const MAX_CARS := 1000


static func read(path: String = FILE) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


## Takes over start values unless [param args] sets them itself.
static func apply_start(values: Dictionary, args: ServerArgs) -> void:
	var port := int(values.get("port", 0))
	if not args.given.has("--port") and port >= 1024 and port <= NetworkSettings.MAX_PORT:
		args.port = port
	var count := int(values.get("max_spieler", 0))
	if not args.given.has("--max") and count > 0 and count <= 64:
		args.max_guests = count
	var cars := int(values.get("verkehr_max_autos", 0))
	if cars > 0 and cars <= MAX_CARS:
		VehicleTraffic.car_limit = cars
	ParkingSetting.server.apply(values)
	var map_id := str(values.get("karte", ""))
	if not args.given.has("--karte") and MapStore.is_valid_name(map_id):
		args.map_id = map_id
		if not args.given.has("--welt"):
			args.world = map_id


## Values that take effect immediately: maximum, password, chat, weather, info response details.
static func apply_live(values: Dictionary, host: GameHost) -> void:
	var hub := host.server_hub()
	var count := int(values.get("max_spieler", 0))
	if count > 0 and count <= 64:
		host.server_core().max_guests = count
	hub.join_password = str(values.get("beitritt_passwort", ""))
	hub.chat.enabled = bool(values.get("chat", true))
	host.server_core().taxi.apply(values)
	ParkingSetting.server.apply(values)
	WeatherDesk.apply_admin(host.server_core(), values)
	ShopSettings.apply_admin(host.server_core(), values)
	DoorDesk.apply_admin(host.server_core(), values)
	CinemaDesk.apply_admin(host.server_core(), values)
	hub.info_extra = {
		"server_name": str(values.get("name", "")).left(40),
		"konten_url": str(values.get("konten_url", "")).left(200),
		"koordinator": str(values.get("koordinator", "")).left(200),
		"konten_ziel": str(values.get("konten_ziel", "")).left(200),
		"passwort": int(not hub.join_password.is_empty()),
		"max": host.server_core().max_guests,
	}
