class_name PieceSources
extends RefCounted
## Where the furniture of the houses comes from. The same name may be in several folders: the
## first one counts, in the order in which the houses were furnished with them.

const ROOT := "res://assets/models/innen/"
const FOLDERS: PackedStringArray = [
	"wohnungsmoebel",
	"moebel",
	"laden",
	"requisiten",
	"bowling",
	"kino",
	"nachtleben",
	"technik",
	"waren",
	"spielgeraete",
	"leuchten",
	"arena",
	"flughafen",
	"gewerbe",
	"haushalt",
	"kraftwerk",
]
## Pieces from outdoors that stand in houses, car parks and their yards.
const OUTDOOR_ROOT := "res://assets/models/"
const OUTDOOR_FOLDERS: PackedStringArray = [
	"props", "strasse", "park", "pflanzen", "buesche", "kleinkram"
]
const OUTDOOR: PackedStringArray = [
	"e_ladesaeule",
	"flutlichtmast",
	"getraenkeautomat",
	"gitterzaun_halb",
	"gitterzaun_hoch",
	"gitterzaun_pfosten",
	"hecke_endstueck",
	"hecke_gerade",
	"hecke_niedrig",
	"lkw_terminal",
	"muelleimer",
	"parkanzeige_wand",
	"parkbank_klassisch",
	"parkscheinautomat",
	"parkschild_aufsatz",
	"parkschild_frei",
	"parkschild_laden",
	"parkschild_lkw",
	"parkschild_wand",
	"parkschild_wand_gross",
	"parkschranke",
	"parkschranke_kurz",
	"parkschranke_lang",
	"picknicktisch",
	"poller_metall",
	"radstopper",
	"snackautomat",
	"spursignal_frei",
	"spursignal_gesperrt",
	"strassenlaterne",
	"stromkasten",
	"trafostation",
]
## Things held in a hand ([NightHands]), no furniture.
const HELD := "hand_"


## {name: path of the GLB}.
static func all() -> Dictionary:
	var out := {}
	for folder: String in FOLDERS:
		if not DirAccess.dir_exists_absolute(ROOT + folder):
			continue
		for file: String in DirAccess.get_files_at(ROOT + folder):
			var part := file.get_basename()
			if file.ends_with(".glb") and not part.begins_with(HELD) and not out.has(part):
				out[part] = ROOT + folder + "/" + file
	for folder: String in OUTDOOR_FOLDERS:
		for part: String in OUTDOOR:
			var path := "%s%s/%s.glb" % [OUTDOOR_ROOT, folder, part]
			if not out.has(part) and ResourceLoader.exists(path):
				out[part] = path
	return out
