class_name PlantAssets
extends RefCounted
## GLB-Pflanzen (Gras, Büsche, Blumen, Hecken) (A2.3): je Name das
## wind-bewusste Mesh (GlbFlattener.flatten_plant) plus extras wie
## anschluss (offene Seiten der Heckenmodule) und modul_laenge_m.
## Rein: lädt die GLBs einmalig und cached Mesh + Metadaten.

## Ordner je Paket.
const DIRS: Dictionary = {
	"gras": "res://assets/models/gras/",
	"buesche": "res://assets/models/buesche/",
	"blumen": "res://assets/models/blumen/"
}
## Alle Namen mit ihrem Paket.
const PROPS: Dictionary = {
	"grasbuechel_kurz": "gras",
	"grasbuechel_lang": "gras",
	"grasbuechel_wild": "gras",
	"grasbuechel_neon": "gras",
	"ziergras": "gras",
	"klee": "gras",
	"rasen_platte": "gras",
	"rasen_wild_platte": "gras",
	"moos_platte": "gras",
	"hecke_gerade": "buesche",
	"hecke_ecke": "buesche",
	"hecke_ende": "buesche",
	"hecke_durchgang": "buesche",
	"hecke_neon": "buesche",
	"kugelbusch": "buesche",
	"buchs_kugel": "buesche",
	"buchs_kegel": "buesche",
	"hortensie": "buesche",
	"rhododendron": "buesche",
	"flieder": "buesche",
	"farn": "buesche",
	"leuchtbusch": "buesche",
	"bambus": "buesche",
	"beet_rund": "blumen",
	"beet_lang": "blumen",
	"beet_neon": "blumen",
	"tulpen": "blumen",
	"rosen": "blumen",
	"lavendel": "blumen",
	"margeriten": "blumen",
	"nachtbluete": "blumen",
	"neon_lilie": "blumen",
	"leuchtpilze": "blumen",
	"pflanzkuebel": "blumen",
	"balkonkasten": "blumen",
}
## Vorgabe für modul_laenge_m.
const DEFAULT_MODULE: float = 2.0
## Vorgabe für fern_ab_m ohne lod_json (0 = keine Fern-Stufe).
const DEFAULT_FERN_AB: float = 0.0
## Suffix des groben Fern-Meshes (B16); im Nah-Mesh ausgeblendet.
const FERN_SUFFIX := "_fern"

static var _meshes: Dictionary = {}
static var _meshes_far: Dictionary = {}
static var _fern_ab: Dictionary = {}
static var _ground: Dictionary = {}
static var _extras: Dictionary = {}
static var _loaded := false


## Das wind-bewusste Mesh des Pflanventyps [prop].
static func mesh(prop: String) -> ArrayMesh:
	_load()
	return _meshes.get(prop, ArrayMesh.new())


## Das grobe Fern-Mesh des Typs (B16); leer ohne `_fern`-Teil.
static func mesh_far(prop: String) -> ArrayMesh:
	_load()
	return _meshes_far.get(prop, ArrayMesh.new())


## Ab dieser Entfernung gilt die Fern-Stufe (lod_json.fern_ab_m, B16).
static func fern_ab(prop: String) -> float:
	_load()
	return float(_fern_ab.get(prop, DEFAULT_FERN_AB))


## Nur-Boden-Mesh (ohne _gras/_lichter-Blätter) für die Platten (A2.4: volle
## Platte ~9k Dreiecke, Boden allein deutlich weniger).
static func mesh_ground(prop: String) -> ArrayMesh:
	_load()
	return _ground.get(prop, mesh(prop))


## Ist [prop] eine kachelbare Bodenplatte?
static func is_plate(prop: String) -> bool:
	return prop.contains("platte")


## Suffixe der Blatt-/Licht-Teile, die das Boden-Mesh auslässt.
static func _ground_skip() -> PackedStringArray:
	return ["_gras", "_lichter"]


## Offene Seiten des Heckenmoduls (z. B. ["x-", "x+"]); leer ohne anschluss.
static func anschluss(prop: String) -> Array:
	_load()
	var raw: Variant = _extras.get(prop, {}).get("anschluss", "")
	if raw is String and not (raw as String).is_empty():
		var parsed: Variant = JSON.parse_string(raw as String)
		if parsed is Array:
			return parsed as Array
	return []


## Modullänge der Hecke (2 m) bzw. Plattenmaß (1 m) aus den extras.
static func module_length(prop: String) -> float:
	_load()
	var extra: Dictionary = _extras.get(prop, {})
	return float(extra.get("modul_laenge_m", extra.get("platte_m", DEFAULT_MODULE)))


## GLBs einmalig laden und cachen.
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for prop: String in PROPS:
		_cache(prop, PROPS[prop])


## Einen Typ cachen: Nah-Mesh ohne _fern, Fern-Mesh, fern_ab, Boden-Mesh, extras.
static func _cache(prop: String, group: String) -> void:
	var inst: Node3D = load(DIRS[group] + prop + ".glb").instantiate()
	var fern := PackedStringArray([FERN_SUFFIX])
	_meshes[prop] = GlbFlattener.flatten_plant(inst, fern)
	_meshes_far[prop] = GlbFlattener.flatten_suffix(inst, FERN_SUFFIX, true)
	var lod := GlbMeta.lod(inst)
	_fern_ab[prop] = float(lod.get("fern_ab_m", DEFAULT_FERN_AB))
	if is_plate(prop):
		_ground[prop] = GlbFlattener.flatten_plant(inst, _ground_skip() + fern)
	_extras[prop] = GlbMeta.extras(inst)
	inst.free()
