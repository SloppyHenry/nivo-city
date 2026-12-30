class_name BuildingMeshCache
extends Resource
## Disk cache per building model (`user://cache/modelle/`): merged far mesh
## plus metadata; near and mid meshes lie in [BuildingNear]. On a warm start this saves
## reading back the GLB meshes ([method Mesh.surface_get_arrays]), which costs seconds with a window (Metal).
## Key: [constant PlanCache.CACHE_VERSION], model path, GLB size, outside tiles,
## corner stones and far match.

const DIR := "user://cache/modelle"
## Raise when flattening or merging changes, so stored meshes are built anew.
const MESH_VERSION := 21
## Separates model key and hash in the file name (doesn't occur in keys).
const SEP := "~"

## Near and mid mesh; null after reading (they come from [BuildingNear] when needed).
var meshes: BuildingNearMeshes = null
## File of [member meshes], empty if it could not be stored.
var near_file := ""
@export var far: Mesh = null
## Bounds of the near mesh, and whether there is a mid stage.
@export var box: AABB = AABB()
@export var has_mid := false
@export var lod: Dictionary = {}
@export var foot: PackedVector2Array = PackedVector2Array()
## Near-mesh bounds cut to the generator plot ([method GlbMeta.plot]), used for placement.
@export var plot: AABB = AABB()
@export var anchor: Variant = null
@export var entrances: Array[Dictionary] = []
## Boxes inside the shell ([method HouseOccluder.bake]).
@export var cores: PackedVector3Array = PackedVector3Array()
## Places for neon ([method CityNeon.bake]).
@export var neon: PackedFloat32Array = PackedFloat32Array()
## Door leaves ([method EntranceDoors.read]) and the wings of a revolving door
## ([method RevolvingDoors.read], empty without one). They are tiny and stay in memory: loading
## the whole model for them stopped the picture.
@export var leaves: Array[Dictionary] = []
@export var wings: Dictionary = {}
## Stage lamps ([method LightRig.read]).
@export var lamps: Dictionary = {}
## Where a shop's model had its lettering ([ShopLettering]); no volume = nowhere.
@export var lettering: AABB = AABB()


## Stored entry for [glb] and [language] or null (missing, outdated, broken).
static func read(glb: String, language: String = "") -> BuildingMeshCache:
	var p := _path(glb, language)
	if not FileAccess.file_exists(p) or not FileAccess.file_exists(BuildingNear.file_of(p)):
		return null
	var res := ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE) as BuildingMeshCache
	if res == null or res.far == null:
		DirAccess.remove_absolute(p)
		return null
	res.near_file = BuildingNear.file_of(p)
	return res


## Stores [entry] atomically (.tmp.res first, then rename); false on error. Without
## the native library nothing is stored: its parts of the entry (neon, inner boxes) are missing.
static func write(glb: String, entry: BuildingMeshCache, language: String = "") -> bool:
	if not ClassDB.class_exists(CityNeon.NATIVE):
		return false
	DirAccess.make_dir_recursive_absolute(DIR)
	var p := _path(glb, language)
	var tmp := p.get_basename() + ".tmp.res"
	if not BuildingNear.write(p, entry.meshes) or ResourceSaver.save(entry, tmp) != OK:
		return false
	if DirAccess.rename_absolute(tmp, p) != OK:
		return false
	entry.near_file = BuildingNear.file_of(p)
	return true


static func _path(glb: String, language: String = "") -> String:
	var f := FileAccess.open(glb, FileAccess.READ)
	var size := 0 if f == null else f.get_length()
	var table := FileAccess.get_file_as_string(FarMatch.TABLE).md5_text()
	var key := glb.trim_prefix(BuildingAssets.MODELS_DIR).trim_suffix(".glb")
	var far := FileAccess.get_md5(FarMatch.generated(key))
	var leaves := (
		",".join(BuildingAssets.LEAVES) + InteriorLeaves.PATTERN + InteriorLeaves.ANY_PATTERN
	)
	leaves += ",".join(StationCars.gate_names(key))
	leaves += ",".join(WorksMachines.part_names(key))
	leaves += str(FacadeTiles.of(key))
	var stones := CornerStones.of(key)
	leaves += "" if stones.is_empty() else str(CornerStones.PROUD_M) + str(stones)
	var lang: String = language if not language.is_empty() else AssetLanguage.active()
	var id := (
		"%d.%d|%s|%d|%s|%s|%s|%s"
		% [PlanCache.CACHE_VERSION, MESH_VERSION, glb, size, table, far, leaves, lang]
	)
	return DIR.path_join("%s%s%s.res" % [key.replace("/", "+"), SEP, id.md5_text()])


## Deletes write leftovers and, per model, all versions except the newest; number of deleted files.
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
