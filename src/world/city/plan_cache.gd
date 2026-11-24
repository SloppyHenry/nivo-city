class_name PlanCache
extends RefCounted
## Plattenspeicher für das Planungsergebnis der Stadt (`user://cache/`).
## Der Schlüssel ist ein Hash aus Karteninhalt, Plan-Dateien, GLB-Größen und
## dem Quelltext der Planer (damit ein Codewechsel den Cache entwertet).
## Ein unlesbarer oder abweichender Cache wird gelöscht, nie zum Absturz.

## Format-Version der Datei; bei Änderung der Struktur erhöhen.
const FORMAT := 1
const DIR := "user://cache"
const MAGIC := "NPC1"
## Ordner, deren Skripte den Schlüssel mitbestimmen.
const CODE_DIRS: Array[String] = [
	"res://src/world/city",
	"res://src/world/streets",
	"res://src/world/greenery",
	"res://src/world/maps",
]
const MODELS := "res://assets/models"


## Schlüssel für [plan_path] mit der aktuell aktiven Karte.
static func key_for(plan_path: String) -> String:
	var parts: PackedStringArray = [str(FORMAT), plan_path, MapSource.active_dir]
	var map_file := (
		MapSource.NEONTAL_DIR if MapSource.active_dir.is_empty() else MapSource.active_dir
	)
	parts.append(FileAccess.get_sha256(map_file.path_join(MapData.FILE)))
	for f: String in _files(plan_path.get_base_dir(), [".json"]):
		if f.begins_with(plan_path.get_basename()):
			parts.append(f + FileAccess.get_sha256(f))
	for dir: String in CODE_DIRS:
		for f: String in _files(dir, [".gd"]):
			parts.append(FileAccess.get_sha256(f))
	for f: String in _files(MODELS, [".glb"]):
		parts.append("%s:%d" % [f, _length(f)])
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


static func _path(map_name: String, kind: String) -> String:
	return DIR.path_join("%s_%s.cache" % [kind, map_name.validate_filename()])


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
		out.append_array(_files(dir.path_join(d), exts))
	out.sort()
	return out
