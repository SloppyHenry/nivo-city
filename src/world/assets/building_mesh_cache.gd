class_name BuildingMeshCache
extends Resource
## Plattencache je Gebäudemodell (`user://cache/modelle/`): verschmolzene Nah- und
## Fern-Meshes plus Metadaten. Spart beim Warmstart das Zurücklesen der GLB-Meshes
## ([method Mesh.surface_get_arrays]), das im Fenster (Metal) Sekunden kostet.
## Schlüssel: [constant PlanCache.CACHE_VERSION], Modellpfad, GLB-Größe und Fern-Abgleich.

const DIR := "user://cache/modelle"
## Trennt Modellschlüssel und Hash im Dateinamen (kommt in Schlüsseln nicht vor).
const SEP := "~"

@export var near: ArrayMesh = null
@export var far: Mesh = null
@export var lod: Dictionary = {}
@export var foot: PackedVector2Array = PackedVector2Array()
@export var anchor: Variant = null


## Gespeicherter Eintrag für [glb] oder null (fehlt, veraltet, kaputt).
static func read(glb: String) -> BuildingMeshCache:
	var p := _path(glb)
	if not FileAccess.file_exists(p):
		return null
	var res := ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE) as BuildingMeshCache
	if res == null or res.near == null or res.far == null:
		DirAccess.remove_absolute(p)
		return null
	return res


## Speichert [entry] atomar (erst .tmp.res, dann umbenennen); false bei Fehler.
static func write(glb: String, entry: BuildingMeshCache) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var p := _path(glb)
	var tmp := p.get_basename() + ".tmp.res"
	if ResourceSaver.save(entry, tmp) != OK:
		return false
	return DirAccess.rename_absolute(tmp, p) == OK


static func _path(glb: String) -> String:
	var f := FileAccess.open(glb, FileAccess.READ)
	var size := 0 if f == null else f.get_length()
	var table := FileAccess.get_file_as_string(FarMatch.TABLE).md5_text()
	var key := glb.trim_prefix(BuildingAssets.MODELS_DIR).trim_suffix(".glb")
	var far := FileAccess.get_md5(FarMatch.generated(key))
	var id := "%d|%s|%d|%s|%s" % [PlanCache.CACHE_VERSION, glb, size, table, far]
	return DIR.path_join("%s%s%s.res" % [key.replace("/", "+"), SEP, id.md5_text()])


## Löscht Schreibreste und je Modell alle Stände außer dem neuesten; Zahl gelöschter Dateien.
static func sweep() -> int:
	var newest := {}
	var removed := 0
	for f: String in DirAccess.get_files_at(DIR):
		var path := DIR.path_join(f)
		if f.ends_with(".tmp.res") or not f.contains(SEP):
			removed += int(DirAccess.remove_absolute(path) == OK)
			continue
		var model := f.get_slice(SEP, 0)
		var old: String = newest.get(model, "")
		if old.is_empty():
			newest[model] = path
			continue
		var keep_new := FileAccess.get_modified_time(path) >= FileAccess.get_modified_time(old)
		removed += int(DirAccess.remove_absolute(old if keep_new else path) == OK)
		if keep_new:
			newest[model] = path
	return removed
