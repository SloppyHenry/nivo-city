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

static var _meshes: Dictionary = {}
static var _radii: Dictionary = {}
static var _lights: Dictionary = {}
static var _loaded := false


## Das wind-bewusste Mesh der Art; Kronen surfaces tragen den Wind-Shader.
static func mesh(species: String) -> ArrayMesh:
	_load()
	return _meshes.get(species, ArrayMesh.new())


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


## Eine Art cachen: Mesh, Kronenradius, Lichtpunkt.
static func _cache(species: String) -> void:
	var inst: Node3D = load(GLB_DIR + species + ".glb").instantiate()
	_meshes[species] = GlbFlattener.flatten_plant(inst, PackedStringArray())
	var extra := GlbMeta.extras(inst)
	_radii[species] = float(extra.get("krone_radius_m", DEFAULT_CROWN_RADIUS))
	_lights[species] = GlbFlattener.part_transform(inst, species + "_lichter").origin
	inst.free()
