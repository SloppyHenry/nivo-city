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
	var text := f.get_as_text()
	if text.is_empty() or _too_deep(text):
		last_errors.append("leere Datei oder zu tiefe Verschachtelung")
		return null
	var raw: Variant = JSON.parse_string(text)
	if not raw is Dictionary:
		last_errors.append("kein JSON-Objekt")
		return null
	last_errors = MapValidator.validate(raw as Dictionary)
	return null if not last_errors.is_empty() else MapCodec.from_dict(raw as Dictionary)


## Schutz vor Verschachtelungsbomben: mehr als 200 offene Klammern => ablehnen.
static func _too_deep(text: String) -> bool:
	var depth := 0
	for ch: String in text:
		if ch == "[" or ch == "{":
			depth += 1
			if depth > 200:
				return true
		elif ch == "]" or ch == "}":
			depth -= 1
	return false


## Schreibt [map] nach `<dir>/karte.json` (Ordner wird angelegt). Prüft vorher.
static func save_map(map: MapData, dir: String) -> bool:
	last_errors = []
	var text := to_text(map)
	if text.is_empty():
		return false
	return save_text(text, dir)


## JSON-Text einer geprüften Karte; "" bei Fehlern (Meldungen in [member last_errors]).
static func to_text(map: MapData) -> String:
	last_errors = []
	if map == null:
		last_errors.append("keine Karte")
		return ""
	var doc := MapCodec.to_dict(map)
	var text := JSON.stringify(doc, "\t", false)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		last_errors.append("Karte nicht als JSON darstellbar")
		return ""
	last_errors = MapValidator.validate(parsed as Dictionary)
	if not last_errors.is_empty() or text.length() > MapData.MAX_BYTES:
		last_errors.append("Karte ungültig oder zu groß, nicht gespeichert")
		return ""
	return text


## Atomares Schreiben: erst `.tmp`, dann umbenennen; die alte Datei bleibt bei Fehlern heil.
## threaded: benutzt kein [member last_errors], nur Rückgabe und push_warning.
static func save_text(text: String, dir: String) -> bool:
	if text.is_empty() or text.length() > MapData.MAX_BYTES or dir.is_empty():
		return false
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		push_warning("MapStore: Ordner nicht anlegbar: %s" % dir)
		return false
	var target := dir.path_join(MapData.FILE)
	var tmp := target + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("MapStore: temporäre Datei nicht schreibbar: %s" % tmp)
		return false
	f.store_string(text)
	if f.get_error() != OK:
		f.close()
		DirAccess.remove_absolute(tmp)
		push_warning("MapStore: Schreiben fehlgeschlagen: %s" % tmp)
		return false
	f.close()
	var err := DirAccess.rename_absolute(tmp, target)
	if err != OK:
		DirAccess.remove_absolute(tmp)
		push_warning("MapStore: Karte nicht umbenannt: %s (%d)" % [target, err])
		return false
	return true
