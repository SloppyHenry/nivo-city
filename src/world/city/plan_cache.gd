class_name PlanCache
extends RefCounted
## Plattenspeicher für das Planungsergebnis der Stadt (`user://cache/`).
## Der Schlüssel ist ein Hash aus [constant CACHE_VERSION], Karteninhalt,
## Plan-Dateien und GLB-Größen. Wer die Planung oder das Meshing ändert, erhöht
## CACHE_VERSION ([code]test_cache_equal[/code] fällt sonst auf).
## Ein unlesbarer oder abweichender Cache wird gelöscht, nie zum Absturz.

## Format-Version der Datei; bei Änderung der Struktur erhöhen.
const FORMAT := 1
const DIR := "user://cache"
const MAGIC := "NPC1"
## Bei jeder Änderung an Planern, Straßen-Mesher, Graph oder Laternen-Layout erhöhen.
const CACHE_VERSION := 7
const MODELS := "res://assets/models"

static var _models := ""


## Schlüssel für [plan_path] mit der aktuell aktiven Karte.
static func key_for(plan_path: String) -> String:
	var parts: PackedStringArray = [
		str(FORMAT), str(CACHE_VERSION), plan_path, MapSource.active_dir
	]
	var map_file := (
		MapSource.NEONTAL_DIR if MapSource.active_dir.is_empty() else MapSource.active_dir
	)
	parts.append(FileAccess.get_sha256(map_file.path_join(MapData.FILE)))
	for f: String in _files(plan_path.get_base_dir(), [".json"]):
		if f.begins_with(plan_path.get_basename()):
			parts.append(f + FileAccess.get_sha256(f))
	parts.append(_models_part())
	return "\n".join(parts).sha256_text()


## Gespeichertes Ergebnis zu [key]; leer bei Fehlen, Abweichung oder Schaden.
static func read(map_name: String, key: String, kind: String = "city") -> Dictionary:
	var path := _path(map_name, kind)
	if not FileAccess.file_exists(path):
		return {}
	var bytes := FileAccess.get_file_as_bytes(path)
	var raw: Variant = bytes_to_var(bytes) if bytes.size() > 8 else null
	if (
		raw is Dictionary
		and raw.get("magic") == MAGIC
		and raw.get("key") == key
		and raw.get("data") is Dictionary
	):
		return raw["data"]
	DirAccess.remove_absolute(path)  # kaputt oder veraltet
	return {}


## Speichert [data] atomar (erst .tmp, dann umbenennen); false bei Fehler.
static func write(map_name: String, key: String, data: Dictionary, kind: String = "city") -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := _path(map_name, kind)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(var_to_bytes({"magic": MAGIC, "key": key, "data": data}))
	f.close()
	return DirAccess.rename_absolute(tmp, path) == OK


## GLB-Namen und -Größen; je Prozess einmal (der Verzeichnislauf kostet ~0,5 s).
static func _models_part() -> String:
	if _models.is_empty():
		var rows := PackedStringArray()
		for f: String in _files(MODELS, [".glb"]):
			rows.append("%s:%d" % [f, _length(f)])
		_models = "\n".join(rows)
	return _models


static func _path(map_name: String, kind: String) -> String:
	# Kartenordner im Namen: gleichnamige Karten (Neontal-Kopie) überschreiben sich nicht.
	var where := MapSource.active_dir.md5_text().left(8)
	return DIR.path_join("%s_%s_%s.cache" % [kind, map_name.validate_filename(), where])


## Name der aktiven Karte für den Dateinamen (leer = Neontal).
static func active_map() -> String:
	var n := MapSource.active_dir.get_file()
	return "neontal" if n.is_empty() else n


static func _length(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return 0 if f == null else f.get_length()


## Dateien mit einer der Endungen unter [dir], rekursiv, sortiert.
static func _files(dir: String, exts: Array[String]) -> PackedStringArray:
	var out := PackedStringArray()
	for f: String in DirAccess.get_files_at(dir):
		for e: String in exts:
			if f.ends_with(e):
				out.append(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		if d == BuildingAssets.FIGURE_GROUP:
			continue
		out.append_array(_files(dir.path_join(d), exts))
	out.sort()
	return out
