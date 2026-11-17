class_name TreeAssets
extends RefCounted
## GLB-Bäume (A2.2): je Art das wind-bewusste Mesh (GlbFlattener.flatten_plant,
## Kronen/Laub/Lichter biegen sich im plant_wind-Shader), der Kronenradius aus
## dem extra krone_radius_m und der Lichtpunkt aus dem lichter-Teil.
## Rein: lädt die GLBs einmalig und cached Mesh + Radius + Lichtpunkt.

## Ordner der Baum-GLBs.
const GLB_DIR := "res://assets/models/baeume/"
## Alle Arten, die der TreePlanner setzt.
const SPECIES: PackedStringArray = [
	"strassenbaum",
	"linde",
	"ahorn",
	"platane",
	"kirsche",
	"ginkgo",
	"neonbaum",
	"fichte",
	"kiefer",
	"birke"
]
## Vorgabe für krone_radius_m, wenn das GLB keines liefert.
const DEFAULT_CROWN_RADIUS: float = 1.5
## Vorgabe für fern_ab_m, wenn das GLB keines liefert (0 = keine Fern-Stufe).
const DEFAULT_FERN_AB: float = 0.0
## Suffix des groben Fern-Meshes (B16); im Nah-Mesh ausgeblendet.
const FERN_SUFFIX := "_fern"

static var _meshes: Dictionary = {}
static var _meshes_far: Dictionary = {}
static var _fern_ab: Dictionary = {}
static var _radii: Dictionary = {}
static var _lights: Dictionary = {}
static var _loaded := false


## Das wind-bewusste Mesh der Art; Kronen surfaces tragen den Wind-Shader.
static func mesh(species: String) -> ArrayMesh:
	_load()
	return _meshes.get(species, ArrayMesh.new())


## Das grobe Fern-Mesh der Art (B16); leer ohne `_fern`-Teil.
static func mesh_far(species: String) -> ArrayMesh:
	_load()
	return _meshes_far.get(species, ArrayMesh.new())


## Ab dieser Entfernung gilt die Fern-Stufe (lod_json.fern_ab_m, B16).
static func fern_ab(species: String) -> float:
	_load()
	return float(_fern_ab.get(species, DEFAULT_FERN_AB))


## Kronenradius der Art aus dem extra krone_radius_m (Mindestabstand im Planner).
static func krone_radius(species: String) -> float:
	_load()
	return float(_radii.get(species, DEFAULT_CROWN_RADIUS))


## Lichtpunkt der Art relativ zum Root (lichter-Teil), für das LightBudget.
static func light_offset(species: String) -> Vector3:
	_load()
	return _lights.get(species, Vector3.ZERO)


## GLBs einmalig laden und cachen.
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for species: String in SPECIES:
		_cache(species)


## Eine Art cachen: Nah-Mesh ohne _fern, Fern-Mesh, fern_ab, Kronenradius, Licht.
static func _cache(species: String) -> void:
	var inst: Node3D = load(GLB_DIR + species + ".glb").instantiate()
	var fern := PackedStringArray([FERN_SUFFIX])
	_meshes[species] = GlbFlattener.flatten_plant(inst, fern)
	_meshes_far[species] = GlbFlattener.flatten_suffix(inst, FERN_SUFFIX, true)
	var lod := GlbMeta.lod(inst)
	_fern_ab[species] = float(lod.get("fern_ab_m", DEFAULT_FERN_AB))
	var extra := GlbMeta.extras(inst)
	_radii[species] = float(extra.get("krone_radius_m", DEFAULT_CROWN_RADIUS))
	_lights[species] = GlbFlattener.part_transform(inst, species + "_lichter").origin
	inst.free()
