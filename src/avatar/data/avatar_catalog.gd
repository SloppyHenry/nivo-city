class_name AvatarCatalog
extends RefCounted
## Teilekatalog aus den Blender-Testbögen (assets/models/menschen/*.glb).
##
## Jede Option nennt eine Spender-Datei und welche Flächen daraus genommen werden:
## [code]roles[/code] ganze Lichtrollen, [code]shared[/code] gemeinsame Rollen (Neon, Metall)
## nur auf [code]bones[/code] und nur, was in [code]ref[/code] fehlt, [code]diff[/code] alles,
## was in der Vergleichsfigur fehlt (Zubehör).

## Ordner aller Teile (Testbögen und Kopfteile), gefüllt über `tools/dev/sync_assets.py`.
const DIR := "res://assets/models/menschen/"
const SLOTS: Array[String] = [
	"koerper", "kopf", "gesicht", "haare", "oberteil", "jacke", "hose", "schuhe", "accessoires"
]
const PART_SLOTS: Array[String] = ["kopf", "oberteil", "jacke", "hose", "schuhe"]
const SHARED: Array[String] = ["neon", "metall", "metall_schatten", "armband"]
## Leggings teilen im Testbogen die Farbe der Schuhe und damit deren Lichtrolle:
## diese Rolle nur auf den Bein-Bones übernehmen und als Unterteil färben.
const LEG_ROLES: Array[String] = ["schuhe"]
const LEG_RENAME: Dictionary = {"schuhe": "unterteil"}
const SKIN: Array[String] = ["haut", "haut_schatten"]
const HEAD_ROLES: Array[String] = [
	"gehaeuse", "gehaeuse_rahmen", "bildschirm_rand", "bildschirm", "aufkleber", "kabel"
]
## Am Kopf-Knochen gehört alles außer Haaren zum Monitor: Blender vergibt Lichtrollen je Farbe,
## teilt das Gehäuse eine Farbe mit der Kleidung, trägt es deren Rolle (Wunsch B102).
const HEAD_CLASH: Array[String] = [
	"oberteil",
	"oberteil_schatten",
	"unterteil",
	"unterteil_schatten",
	"jacke",
	"jacke_schatten",
	"schuhe",
	"unbekannt"
]
const HEAD_RENAME: Dictionary = {
	"oberteil": "gehaeuse",
	"oberteil_schatten": "gehaeuse_rahmen",
	"unterteil": "gehaeuse",
	"unterteil_schatten": "gehaeuse_rahmen",
	"jacke": "gehaeuse",
	"jacke_schatten": "gehaeuse_rahmen",
	"schuhe": "gehaeuse",
	"unbekannt": "gehaeuse_rahmen"
}
const UPPER: Array[String] = [
	"Spine",
	"Chest",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftUpperArm",
	"RightUpperArm",
	"LeftLowerArm",
	"RightLowerArm",
	"LeftHand",
	"RightHand"
]
const LOWER: Array[String] = [
	"Hips", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"
]
const FEET: Array[String] = ["LeftFoot", "RightFoot"]
const MONITORS: Array[String] = [
	"crt", "flach", "rund", "handy", "tv", "laptop", "tablet", "konsole", "terminal", "uhr"
]
const FRISUREN: Array[String] = [
	"glatze",
	"stoppel",
	"kurz",
	"seitenscheitel",
	"bob",
	"lang",
	"locken",
	"afro",
	"locs",
	"zoepfe",
	"dutt",
	"pferdeschwanz",
	"undercut",
	"irokese",
	"space_buns"
]
const KOPFBEDECKUNGEN: Array[String] = [
	"keine",
	"cap",
	"muetze",
	"hut",
	"kopftuch",
	"turban",
	"kopfhoerer",
	"stirnband",
	"katzenohren",
	"bandana",
	"sturmhaube",
	"maske",
	"helm",
	"polizeimuetze",
]
const KOPFTEIL_ROLES: Array[String] = [
	"haar", "haar_ansatz", "kopfbedeckung", "kopfbedeckung_schatten", "kopfhoerer", "neon"
]
const EXPRESSIONS: Array[String] = [
	"neutral",
	"froh",
	"lachen",
	"cool",
	"zwinkern",
	"verliebt",
	"sterne",
	"muede",
	"verwirrt",
	"ueberrascht",
	"wuetend",
	"traurig",
	"musik",
	"herz",
	"fehler",
	"laden"
]
## Teile im Kleidungs-Testbogen nach Namen (die Dateinummern ändern sich mit jedem Bogen).
const TOPS: Array[String] = ["tshirt", "tanktop", "langarm", "hemd", "hoodie", "pulli", "bauchfrei"]
const BOTTOMS: Array[String] = [
	"hose", "shorts", "rock", "midirock", "leggings", "cargo", "kleid", "overall"
]
## Berufskleidung (B58–B66): im Editor wählbar, der Zufall nimmt sie nie.
const WORK: Dictionary = {
	"jacke": ["warnweste", "uniformjacke", "sakko", "robe", "feuerwehrjacke"],
	"hose": ["overall"],
	"accessoires": ["handschuhe", "kuriertasche"],
}
## Kopfbedeckungen der Berufe (Zufall nimmt sie nie).
const WORK_HATS: Array[String] = ["helm", "polizeimuetze", "sturmhaube", "maske"]
## Zubehör-Testbogen: je vier Figuren teilen denselben Körper (Blender `zubehoer_test`), die
## Vergleichsfigur für den Unterschied ist die Figur vier Plätze weiter. Zugeordnet nach Namen.
## Rollstuhl: Avatar tauscht dafür die Clips ([constant Avatar.WHEELCHAIR_FILE]).
const NO_ACCESSORY: Array[String] = []

var _options: Dictionary = {}


func _init() -> void:
	for slot: String in PART_SLOTS:
		_options[slot] = {}
	for m: String in MONITORS:
		_add("kopf", m, "monitor_" + m, HEAD_ROLES, ["Head"], "")
		_options["kopf"][m]["bone_roles"] = HEAD_CLASH
		_options["kopf"][m]["rename"] = HEAD_RENAME
	var top: Array[String] = ["oberteil", "oberteil_schatten", "knoepfe"]
	var jacket: Array[String] = [
		"jacke", "jacke_schatten", "leuchtstreifen", "abzeichen", "robe_kragen"
	]
	var bottom: Array[String] = ["unterteil", "unterteil_schatten"]
	for file: String in _files("kleid_"):
		var id: String = file.split("_", true, 2)[2]
		if id in TOPS:
			_add("oberteil", id, file, top + SKIN, UPPER, _file_of("tshirt"))
		elif id in BOTTOMS:
			var legs: Array[String] = LOWER.duplicate()
			if id in ["kleid", "overall"]:
				legs.append_array(["Spine", "Chest"])
			_add("hose", id, file, bottom + SKIN, legs, _file_of("hose"))
			_options["hose"][id]["bone_roles"] = LEG_ROLES
			_options["hose"][id]["rename"] = LEG_RENAME
		elif id.ends_with("_shorts"):
			_add("schuhe", id.get_slice("_", 0), file, ["schuhe", "sohle"], FEET, "")
		else:
			_add("jacke", id, file, jacket, UPPER + LOWER, _file_of("tshirt"))
	_add("schuhe", "sneaker", _file_of("tshirt"), ["schuhe", "sohle"], FEET, "")
	_add("jacke", "keine", "", [], [], "")


## true für Berufskleidung und -zubehör ([constant WORK], [constant WORK_HATS]).
static func is_work(slot: String, id: String) -> bool:
	return (WORK.get(slot, []) as Array).has(id) or (slot == "kopfbedeckung" and id in WORK_HATS)


## Optionen eines Slots in fester Reihenfolge.
func options(slot: String) -> Array[String]:
	var out: Array[String] = []
	if slot == "accessoires":
		out.assign(_accessory_files().keys())
	elif slot == "gesicht":
		out = EXPRESSIONS.duplicate()
	elif slot == "frisur":
		out = FRISUREN.duplicate()
	elif slot == "kopfbedeckung":
		out = KOPFBEDECKUNGEN.duplicate()
	elif _options.has(slot):
		out.assign((_options[slot] as Dictionary).keys())
	out.sort()
	return out


## Bauplan einer Option, leeres Dictionary, wenn unbekannt.
func spec(slot: String, id: String) -> Dictionary:
	if slot == "accessoires":
		var files: Dictionary = _accessory_files()
		if not files.has(id):
			return {}
		var all: Array[String] = _files("zub_")
		var i: int = all.find(files[id])
		var partner: String = all[(i + 4) % all.size()]
		return {"file": files[id], "roles": [], "bones": [], "ref": "", "diff": partner}
	return (_options.get(slot, {}) as Dictionary).get(id, {})


## Kopfteile (`kt_*`) für Gehäuse, Frisur und Kopfbedeckung nach den Blender-Regeln.
func head_specs(gehaeuse: String, frisur: String, hut: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if hut == "keine":
		if frisur != "glatze":
			var f: String = "kt_%s_haar_%s" % [gehaeuse, frisur]
			if ResourceLoader.exists(DIR + f + ".glb"):
				out.append(_teil_spec(f))
		return out
	var covered: bool = ["cap", "muetze", "hut", "bandana", "helm", "polizeimuetze"].has(hut)
	var with_hair: bool = ["kopfhoerer", "stirnband", "katzenohren", "maske"].has(hut)
	var hut_file: String = "kt_%s_hut_%s" % [gehaeuse, hut]
	if ResourceLoader.exists(DIR + hut_file + ".glb"):
		out.append(_teil_spec(hut_file))
	if hut in ["kopftuch", "turban", "sturmhaube"]:
		return out
	if frisur == "glatze":
		return out
	var hair_file: String = ""
	if covered:
		hair_file = "kt_%s_haar_%s_unter_hut" % [gehaeuse, frisur]
	elif with_hair:
		hair_file = "kt_%s_haar_%s" % [gehaeuse, frisur]
	if hair_file != "" and ResourceLoader.exists(DIR + hair_file + ".glb"):
		out.append(_teil_spec(hair_file))
	return out


func _teil_spec(file: String) -> Dictionary:
	return {"file": file, "roles": KOPFTEIL_ROLES.duplicate(), "bones": [], "ref": "", "diff": ""}


func _add(
	slot: String, id: String, file: String, roles: Array[String], bones: Array[String], ref: String
) -> void:
	_options[slot][id] = {"file": file, "roles": roles, "bones": bones, "ref": ref, "diff": ""}


## Testbogen-Datei eines Kleidungsteils nach Namen ("tshirt" → "kleid_00_tshirt").
static func _file_of(id: String) -> String:
	for f: String in _files("kleid_"):
		if f.split("_", true, 2)[2] == id:
			return f
	return ""


## Zubehör-Name → Datei ("tasche" → "zub_02_tasche").
static func _accessory_files() -> Dictionary:
	var out := {}
	for f: String in _files("zub_"):
		var id: String = f.split("_", true, 2)[2]
		if not id in NO_ACCESSORY:
			out[id] = f
	return out


static func _files(prefix: String) -> Array[String]:
	var out: Array[String] = []
	for f: String in ResourceLoader.list_directory(DIR):
		if f.begins_with(prefix) and f.ends_with(".glb"):
			out.append(f.get_basename())
	out.sort()
	return out
