class_name CacheSweep
extends RefCounted
## Räumt `user://cache` auf: Plan- und Straßen-Caches von Karten, die es nicht
## mehr gibt, Reste abgebrochener Schreibvorgänge, den alten Mesh-Ordner
## (`meshes`, vor [constant BuildingMeshCache.DIR]) und den alten Kachel-Cache.
## Läuft je Programmstart einmal im Hintergrund ([method start]).

const DIR := "user://cache"
const OLD_DIRS: Array[String] = ["meshes", "tiles"]

static var _started := false


## Startet das Aufräumen einmal je Prozess auf einem Worker-Thread.
static func start() -> void:
	if _started:
		return
	_started = true
	var keep := known_places()
	WorkerThreadPool.add_task(func() -> void: sweep(DIR, keep), false, "CacheSweep")


## Ortskennungen (wie in [method PlanCache._path]) aller vorhandenen Karten.
static func known_places() -> Dictionary:
	var keep := {"".md5_text().left(8): true}
	for d: String in DirAccess.get_directories_at(MapStore.RES_ROOT):
		keep[MapStore.RES_ROOT.path_join(d).md5_text().left(8)] = true
	for entry: Dictionary in MapLibrary.list():
		keep[MapLibrary.user_dir(String(entry["id"])).md5_text().left(8)] = true
	return keep


## Löscht in [param dir] alles Veraltete; gibt die Zahl gelöschter Dateien zurück.
static func sweep(dir: String, keep: Dictionary) -> int:
	var removed := 0
	for f: String in DirAccess.get_files_at(dir):
		if stale_file(f, keep) and DirAccess.remove_absolute(dir.path_join(f)) == OK:
			removed += 1
	for old: String in OLD_DIRS:
		removed += remove_tree(dir.path_join(old))
	removed += BuildingMeshCache.sweep()
	return removed


## true für `.tmp`-Reste, Dateien ohne Ortskennung und solche fremder Orte.
static func stale_file(name: String, keep: Dictionary) -> bool:
	if name.ends_with(".tmp"):
		return true
	if not name.ends_with(".cache"):
		return false
	var stem := name.get_basename()
	var place := stem.get_slice("_", stem.get_slice_count("_") - 1)
	if place.length() != 8 or not place.is_valid_hex_number():
		return true
	return not keep.has(place)


## Löscht [param dir] samt Inhalt; Zahl gelöschter Dateien.
static func remove_tree(dir: String) -> int:
	if not DirAccess.dir_exists_absolute(dir):
		return 0
	var n := 0
	for f: String in DirAccess.get_files_at(dir):
		if DirAccess.remove_absolute(dir.path_join(f)) == OK:
			n += 1
	for d: String in DirAccess.get_directories_at(dir):
		n += remove_tree(dir.path_join(d))
	DirAccess.remove_absolute(dir)
	return n
