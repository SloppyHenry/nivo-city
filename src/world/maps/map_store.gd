class_name MapStore
extends RefCounted
## Lädt und speichert Karten als Ordner mit `karte.json`: Spielerkarten unter
## `user://karten/<name>/`, mitgelieferte unter `res://resources/karten/<name>/`.
## Fremde Dateien: Größenlimit, JSON-Typprüfung ([MapValidator]), Versionsprüfung.
## Es wird nie Code oder eine Ressource geladen, nur Text.

const USER_ROOT := "user://karten"
const RES_ROOT := "res://resources/karten"
const NAME_PATTERN := "^[a-zA-Z0-9_-]{1,40}$"

## Letzte Fehlermeldungen von [method load_map] / [method save_map].
static var last_errors: Array[String] = []


## Ordner einer Spielerkarte; leer bei ungültigem Namen (kein Pfad-Ausbruch).
static func user_dir(map_name: String) -> String:
	return "%s/%s" % [USER_ROOT, map_name] if is_valid_name(map_name) else ""


static func is_valid_name(map_name: String) -> bool:
	return RegEx.create_from_string(NAME_PATTERN).search(map_name) != null


## Lädt `<dir>/karte.json`; bei Fehlern null und [member last_errors].
static func load_map(dir: String) -> MapData:
	last_errors = []
	var path := dir.path_join(MapData.FILE)
	if not FileAccess.file_exists(path):
		last_errors.append("Datei fehlt: %s" % path)
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		last_errors.append("nicht lesbar: %s" % path)
		return null
	if f.get_length() > MapData.MAX_BYTES:
		last_errors.append("Datei zu groß (über %d Bytes)" % MapData.MAX_BYTES)
		return null
	var raw: Variant = JSON.parse_string(f.get_as_text())
	if not raw is Dictionary:
		last_errors.append("kein JSON-Objekt")
		return null
	last_errors = MapValidator.validate(raw as Dictionary)
	return null if not last_errors.is_empty() else MapCodec.from_dict(raw as Dictionary)


## Schreibt [map] nach `<dir>/karte.json` (Ordner wird angelegt). Prüft vorher.
static func save_map(map: MapData, dir: String) -> bool:
	last_errors = []
	var doc := MapCodec.to_dict(map)
	var text := JSON.stringify(doc, "\t", false)
	last_errors = MapValidator.validate(JSON.parse_string(text) as Dictionary)
	if not last_errors.is_empty() or text.length() > MapData.MAX_BYTES:
		last_errors.append("Karte ungültig oder zu groß, nicht gespeichert")
		return false
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		last_errors.append("Ordner nicht anlegbar: %s" % dir)
		return false
	var f := FileAccess.open(dir.path_join(MapData.FILE), FileAccess.WRITE)
	if f == null:
		last_errors.append("nicht schreibbar: %s" % dir)
		return false
	f.store_string(text)
	f.close()
	return true
