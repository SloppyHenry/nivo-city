class_name PropModels
extends RefCounted
## Model groups [constant PROPS] (street and park furniture, fences, stones, waterside) and
## [constant PLANTS] (hedges, bushes, flowers, grasses). Every model comes twice: `<name>` and
## `<name>_neon` with glowing edges. Here stands which of them follow older models: on the
## sidewalks ([constant STREET]) and in saved maps ([constant REPLACED]).

const PROPS := "props"
const PLANTS := "pflanzen"
## Clear glass (shelter, greenhouse): stays see-through when models are merged.
const CLEAR_GLASS := "vx_glas_c8e6f5"

## Furniture type of the [StreetFurniturePlanner] -> models; the spot decides which one stands
## there, so server and players agree and the planner's random sequence stays the same.
const STREET: Dictionary = {
	"parkbank": ["parkbank_klassisch_neon", "parkbank_klassisch_neon", "parkbank_modern_neon"],
	"muelleimer": ["muelleimer_stadt_neon"],
	"hydrant": ["hydrant_neon"],
	"poller":
	[
		"poller_metall_neon",
		"poller_stein_neon",
		"poller_leuchte_neon",
		"briefkasten_neon",
		"stromkasten_neon",
	],
	"fahrradstaender": ["fahrradstaender_leer_neon", "fahrradstaender_besetzt_neon"],
	"parkautomat": ["parkscheinautomat_neon"],
	"bushaltestelle": ["bushaltestelle_neon"],
	"litfasssaeule": ["litfasssaeule_neon"],
	"ladesaeule": ["e_ladesaeule_neon"],
}

## Older model -> successor; saved maps keep their keys and get the new model.
const REPLACED: Dictionary = {
	"strasse/parkbank": "props/parkbank_klassisch_neon",
	"strasse/muelleimer": "props/muelleimer_stadt_neon",
	"strasse/hydrant": "props/hydrant_neon",
	"strasse/poller": "props/poller_metall_neon",
	"strasse/fahrradstaender": "props/fahrradstaender_leer_neon",
	"strasse/parkautomat": "props/parkscheinautomat_neon",
	"strasse/bushaltestelle": "props/bushaltestelle_neon",
	"strasse/litfasssaeule": "props/litfasssaeule_neon",
	"strasse/ladesaeule": "props/e_ladesaeule_neon",
	"strasse/laterne_alt": "props/parklaterne_neon",
	"park/picknicktisch": "props/picknicktisch_neon",
	"park/trinkbrunnen": "props/trinkbrunnen_neon",
	"park/tischtennis": "props/tischtennisplatte_neon",
	"park/pavillon": "props/pavillon_neon",
	"park/sandkasten": "props/sandkasten_neon",
	"park/brunnen": "props/springbrunnen_neon",
	"buesche/hecke_gerade_s0": "pflanzen/hecke_gerade",
	"buesche/hecke_neon_s0": "pflanzen/hecke_gerade_neon",
	"buesche/hecke_ende_s0": "pflanzen/hecke_gerade",
	"buesche/kugelbusch_s0": "pflanzen/busch_rund",
	"buesche/leuchtbusch_s0": "pflanzen/busch_rund_neon",
	"buesche/flieder_s0": "pflanzen/busch_blueten",
	"buesche/hortensie_s0": "pflanzen/busch_blueten",
	"buesche/rhododendron_s0": "pflanzen/strauch_wild",
	"buesche/buchs_kugel_s0": "pflanzen/formschnitt_kugel",
	"buesche/farn_s0": "pflanzen/farn",
	"blumen/lavendel_s0": "pflanzen/lavendel",
	"blumen/margeriten_s0": "pflanzen/wildblumen",
	"gras/ziergras_s0": "pflanzen/wildgras_hoch",
}

## Older models without a fitting successor for saved maps (other shape), no longer offered.
const RETIRED: Array[String] = ["buesche/hecke_ecke_s0", "buesche/hecke_durchgang_s0"]

## Models that stand on the sidewalk and snap to it in build mode.
const SIDEWALK: Array[String] = [
	"ampel",
	"briefkasten",
	"bushaltestelle",
	"e_ladesaeule",
	"fahrradstaender_besetzt",
	"fahrradstaender_leer",
	"hydrant",
	"litfasssaeule",
	"muelleimer_stadt",
	"parkbank_klassisch",
	"parkbank_modern",
	"parklaterne",
	"parkscheinautomat",
	"poller_leuchte",
	"poller_metall",
	"poller_stein",
	"stromkasten",
]

## Models without a foot for house walls -> usual height of their lower edge (m).
const WALL: Dictionary[String, float] = {
	"parkanzeige_wand": 2.75,
	"parkschild_wand": 3.75,
	"parkschild_wand_gross": 4.5,
	"spursignal_frei": 3.25,
	"spursignal_gesperrt": 3.25,
}
## Video boards for house walls, by the beginning of their name -> usual height (m).
const BOARDS: Dictionary[String, float] = {"quer": 6.0, "hoch": 5.0, "band": 5.0, "fahne": 5.0}


## Key ("group/model") of the furniture [param prop] standing at [param at].
static func street_key(prop: String, at: Vector3) -> String:
	if not STREET.has(prop):
		return "strasse/" + prop
	var list: Array = STREET[prop]
	var spot := absi(hash(Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0))))
	return "%s/%s" % [PROPS, list[spot % list.size()]]


## Whether [param key] is one of the [constant SIDEWALK] models (either look).
static func on_sidewalk(key: String) -> bool:
	return key.begins_with(PROPS + "/") and SIDEWALK.has(key.get_slice("/", 1).trim_suffix("_neon"))


## Usual height of the wall sign [param key] (either look), 0 for everything that stands.
static func wall_height(key: String) -> float:
	if ScreenBoards.is_board(key):
		return BOARDS.get(key.get_slice("/", 1).get_slice("_", 0), 0.0)
	if not key.begins_with(PROPS + "/"):
		return 0.0
	return WALL.get(key.get_slice("/", 1).trim_suffix("_neon"), 0.0)


static func is_clear_glass(material: Material) -> bool:
	return material != null and material.resource_name == CLEAR_GLASS
