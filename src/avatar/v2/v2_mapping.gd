class_name V2Mapping
extends RefCounted
## 1:1 mapping from AvatarConfig (Voxel IDs) to NivopixelV2 (Smooth/Quaternius) GLBs,
## head anchors, hair-vs-hat rules, body outfits, body forms and skeleton bone aliases.

const DIR := "res://assets/models/nivopixelv2/"
const MAPPING_FILE := DIR + "stil_mapping.json"
const ANKER_FILE := DIR + "koepfe_anker.json"

## Editor categories in 3D-Figuren mode.
const SLOTS: Array[String] = ["koerper", "kopf", "gesicht", "haare", "outfit", "accessoires"]
## Headwear that keeps its own authentic GLB colors (no color picker in the editor).
const FIXED_COLOR_HATS: Array[String] = [
	"keine",
	"krone",
	"kochmuetze",
	"polizeimuetze",
	"bauhelm",
	"helm",
	"zylinder",
]
const HEADS: Array[String] = [
	"crt", "tv", "handy", "rund", "laptop", "tablet", "konsole", "terminal", "uhr"
]
const FRISUREN: Array[String] = [
	"glatze",
	"stoppel",
	"kurz",
	"seitenscheitel",
	"stacheln",
	"iro",
	"bob",
	"lang",
	"locken",
	"afro",
	"locs",
	"zoepfe",
	"undercut",
	"pferdeschwanz",
	"dutt",
	"space_buns",
]
const KOPFBEDECKUNGEN: Array[String] = [
	"keine",
	"cap",
	"muetze",
	"filzhut",
	"zylinder",
	"bandana",
	"kopftuch",
	"turban",
	"kopfhoerer",
	"stirnband",
	"katzenohren",
	"sturmhaube",
	"maske",
	"bauhelm",
	"polizeimuetze",
	"kochmuetze",
	"krone",
]
const ACCESSORIES: Array[String] = [
	"besen",
	"tablett",
	"pfannenwender",
	"rucksack",
	"aktentasche",
	"kaffeebecher",
	"regenschirm",
	"handy",
	"tasche",
	"kuriertasche",
	"ohrringe",
	"hoergeraet",
	"uhr_led",
	"antenne",
	"handschuhe",
	"tauchermaske",
	"schnorchel",
	"tauchflasche",
	"flossen",
	"tauchlampe",
	"unterwasser_scooter",
]
const OUTFITS: Array[String] = [
	"casual_m",
	"casual_f",
	"casual2_m",
	"casual2_f",
	"casual3_m",
	"casual3_f",
	"suit_m",
	"suit_f",
	"classy_m",
	"classy_f",
	"worker_m",
	"worker_f",
	"strassenfeger",
	"chef_m",
	"chef_f",
	"pommes_koch",
	"doctor_m",
	"doctor_f",
	"soldier_m",
	"soldier_f",
	"ninja_m",
	"ninja_f",
	"bade_shorts",
	"bade_boardshorts",
	"bade_schwimmhose",
	"bikini_sport",
	"bikini_neckholder",
	"bikini_tankini",
	"badeanzug_klassisch",
	"badeanzug_sport",
	"badeanzug_streifen",
	"neopren_lang",
	"neopren_kurz",
	"uv_shirt",
]
const CASUAL_OUTFITS: Array[String] = [
	"casual_m",
	"casual_f",
	"casual2_m",
	"casual2_f",
	"casual3_m",
	"casual3_f",
	"suit_m",
	"suit_f",
	"classy_m",
	"classy_f",
]
const FORMS: Array[String] = [
	"mittel_kurvig",
	"athletisch",
	"gross_breit",
	"gross_schlank",
	"klein_kraeftig",
	"rund_gemuetlich",
	"jugend",
	"kind",
	"senior",
	"stilisiert",
]

## Voxel hair IDs whose V2 stem has another name in stil_mapping.json.
const HAIR_FALLBACK: Dictionary = {"irokese": "iro"}
## Voxel headwear IDs -> V2 editor IDs.
const HAT_FALLBACK: Dictionary = {"hut": "filzhut", "helm": "bauhelm"}
## V2-only IDs -> Voxel equivalents when switching back to Voxel mode.
const VOXEL_HAIR_ALIAS: Dictionary = {"iro": "irokese", "zopf": "pferdeschwanz", "stacheln": "kurz"}
const VOXEL_HAT_ALIAS: Dictionary = {
	"zylinder": "hut", "filzhut": "hut", "bauhelm": "helm", "kochmuetze": "hut", "krone": "hut"
}
## Voxel bone name -> Quaternius skeleton bone name.
const BONE_ALIASES: Dictionary = {
	"Head": "Head",
	"Neck": "Neck",
	"Chest": "Torso",
	"Spine": "Torso",
	"Hips": "Hips",
	"RightHand": "Fist.R",
	"LeftHand": "Fist.L",
	"RightUpperArm": "UpperArm.R",
	"LeftUpperArm": "UpperArm.L",
	"RightLowerArm": "LowerArm.R",
	"LeftLowerArm": "LowerArm.L",
	"LeftUpperLeg": "UpperLeg.L",
	"RightUpperLeg": "UpperLeg.R",
	"LeftFoot": "Foot.L",
	"RightFoot": "Foot.R",
}

static var _mapping: Dictionary = {}
static var _anker: Dictionary = {}


static func mapping() -> Dictionary:
	if _mapping.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAPPING_FILE))
		_mapping = data as Dictionary if data is Dictionary else {}
	return _mapping


static func anker() -> Dictionary:
	if _anker.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ANKER_FILE))
		_anker = data as Dictionary if data is Dictionary else {}
	return _anker


## Resolves a relative path from stil_mapping.json into `res://assets/models/nivopixelv2/...`.
static func resolve(rel: String) -> String:
	if rel.is_empty():
		return ""
	var clean := rel.replace("/export/einzeln/", "/").replace("/export/", "/")
	if ResourceLoader.exists(DIR + clean):
		return DIR + clean
	if ResourceLoader.exists(DIR + rel):
		return DIR + rel
	return ""


## Maps a Voxel bone name to the corresponding Quaternius bone name.
static func bone_name(voxel_bone: String) -> String:
	return str(BONE_ALIASES.get(voxel_bone, voxel_bone))


## GLB path for monitor head [param gehaeuse].
static func head_glb(gehaeuse: String) -> String:
	var table: Dictionary = mapping().get("gehaeuse", {})
	var rel: Variant = table.get(gehaeuse, table.get("crt", ""))
	return resolve(str(rel)) if rel != null else ""


## Canonical V2 head key ("flach" -> "laptop", "crt" -> "crt", ...).
static func head_key(gehaeuse: String) -> String:
	var glb := head_glb(gehaeuse)
	var stem := glb.get_file().get_basename()
	return stem.trim_prefix("kopf_") if stem.begins_with("kopf_") else "crt"


## Head anchor {top_z: float, hat_scale: float} in Godot Y-up coordinates.
static func head_anchor(gehaeuse: String) -> Dictionary:
	var key := head_key(gehaeuse)
	var heads: Dictionary = anker().get("koepfe", {})
	var raw: Dictionary = heads.get(
		key, heads.get("kopf_" + key, {"top_z": 0.45, "hat_scale": 1.0})
	)
	return {
		"top_z": float(raw.get("top_z", 0.45)),
		"hat_scale": float(raw.get("hat_scale", 1.0)),
	}


## Canonical V2 hair stem ("irokese" -> "iro", "glatze" -> "").
static func hair_stem(frisur: String) -> String:
	var table: Dictionary = mapping().get("frisur", {})
	var key: String = str(HAIR_FALLBACK.get(frisur, frisur))
	if key == "hinweis":
		return ""
	var val: Variant = table.get(key)
	if not val is String:
		return ""
	var s: String = val
	if s.ends_with(".glb"):
		return s.get_file().get_basename().trim_prefix("haar_")
	return s


## Tailored GLB path for [param frisur] on head [param gehaeuse]; "" for glatze or missing.
static func hair_glb(frisur: String, gehaeuse: String = "crt", under_hat: bool = false) -> String:
	var stem := hair_stem(frisur)
	if stem.is_empty():
		return ""
	var suffix := "_unter_hut" if under_hat else ""
	var path := resolve("kopfbedeckung/haar_%s_%s%s.glb" % [head_key(gehaeuse), stem, suffix])
	if not path.is_empty():
		return path
	return "" if under_hat else resolve("kopfbedeckung/haar_%s.glb" % stem)


## True if [param frisur] has a dedicated `*_unter_hut.glb` variant (see koepfe_anker.json).
static func has_under_hut(frisur: String) -> bool:
	var stem := hair_stem(frisur)
	if stem.is_empty():
		return false
	var rules: Dictionary = anker().get("haar_hut_regel", {})
	var list: Array = rules.get("frisuren_mit_unter_hut_variante", [])
	return list.has(stem)


## Effective hair GLB for head + hairstyle + headwear following koepfe_anker.json rules.
static func hair_glb_for(gehaeuse: String, frisur: String, hut: String) -> String:
	var glb := hat_glb(hut)
	var rules: Dictionary = anker().get("haar_hut_regel", {})
	var all_hidden: Array = rules.get("versteckt_alle_haare", [])
	if not glb.is_empty() and all_hidden.has(glb.get_file().get_basename()):
		return ""
	if hides_hair(hut):
		return hair_glb(frisur, gehaeuse, true) if has_under_hut(frisur) else ""
	return hair_glb(frisur, gehaeuse, false)


## GLB path for headwear [param hut]; "" for keine. With [param gehaeuse] the per-head fit
## `hut_<kopf>_<hut>.glb` (mounted at scale 1) wins over the CRT fallback (scaled by hat_scale).
static func hat_glb(hut: String, gehaeuse: String = "") -> String:
	var table: Dictionary = mapping().get("kopfbedeckung", {})
	var key: String = str(HAT_FALLBACK.get(hut, hut))
	var rel: Variant = table.get(key)
	var fallback := resolve(str(rel)) if rel is String else ""
	if gehaeuse.is_empty() or fallback.is_empty():
		return fallback
	var stem := fallback.get_file().get_basename().trim_prefix("hut_")
	var tailored := resolve("kopfbedeckung/hut_%s_%s.glb" % [head_key(gehaeuse), stem])
	return tailored if not tailored.is_empty() else fallback


## True if [param hut] hides top hair according to koepfe_anker.json.
static func hides_hair(hut: String) -> bool:
	var glb := hat_glb(hut)
	if glb.is_empty():
		return false
	var stem := glb.get_file().get_basename()
	var rules: Dictionary = anker().get("haar_hut_regel", {})
	var hidden: Array = rules.get("versteckt_top_haare", [])
	return hidden.has(stem)


## GLB path for the body outfit of [param cfg].
static func body_glb(cfg: AvatarConfig) -> String:
	var id := outfit_id_for(cfg)
	var path := resolve("koerper/koerper_%s.glb" % id)
	return path if not path.is_empty() else resolve("koerper/koerper_casual_m.glb")


## Effective V2 outfit ID: explicit [member AvatarConfig.v2_outfit] or derived from Voxel parts.
static func outfit_id_for(cfg: AvatarConfig) -> String:
	if not cfg.v2_outfit.is_empty() and OUTFITS.has(cfg.v2_outfit):
		return cfg.v2_outfit
	var jacke: String = str(cfg.parts.get("jacke", "keine"))
	var hose: String = str(cfg.parts.get("hose", "hose"))
	var top: String = str(cfg.parts.get("oberteil", "tshirt"))
	var fem: bool = hose in ["rock", "midirock", "kleid", "leggings"] or top == "bauchfrei"
	var sfx := "_f" if fem else "_m"
	var own := V2Jackets.body_of(jacke)
	if not own.is_empty():
		return own + sfx
	match jacke:
		"warnweste":
			return "strassenfeger"
		"uniformjacke":
			return "soldier" + sfx
		"sakko":
			return "suit" + sfx
		"robe":
			return "doctor" + sfx
		"feuerwehrjacke":
			return "soldier" + sfx
		"blazer", "trenchcoat":
			return "classy" + sfx
	if hose == "overall":
		return "worker" + sfx
	if top == "hemd":
		return "classy" + sfx
	if top in ["hoodie", "pulli", "langarm"]:
		return "casual2" + sfx
	if top in ["tanktop", "bauchfrei"]:
		return "casual3" + sfx
	return "casual" + sfx


## Body form scaling Vector3 in Godot Y-up coordinates (Blender [sx, sy, sz] -> Godot (sx, sz, sy)).
static func form_scale(form_id: String) -> Vector3:
	if form_id.is_empty():
		return Vector3.ONE
	var table: Dictionary = mapping().get("form_skalierung", {})
	var arr: Variant = table.get(form_id)
	if not arr is Array or (arr as Array).size() < 3:
		return Vector3.ONE
	var a := arr as Array
	return Vector3(float(a[0]), float(a[2]), float(a[1]))


## Accessory entry {glb: String, bone: String}; empty dict if not mapped in V2.
static func accessory_entry(id: String) -> Dictionary:
	var table: Dictionary = mapping().get("zubehoer", {})
	var raw: Variant = table.get(id)
	if not raw is Dictionary:
		return {}
	var glb := resolve(str((raw as Dictionary).get("glb", "")))
	if glb.is_empty():
		return {}
	return {"glb": glb, "bone": str((raw as Dictionary).get("bone", "RightHand"))}


## Options for category [param slot] in the 3D-Figuren editor.
static func options(slot: String) -> Array[String]:
	match slot:
		"kopf":
			return HEADS.duplicate()
		"gesicht":
			return AvatarCatalog.EXPRESSIONS.duplicate()
		"frisur":
			return FRISUREN.duplicate()
		"kopfbedeckung":
			return KOPFBEDECKUNGEN.duplicate()
		"outfit":
			return OUTFITS.duplicate()
		"form":
			return FORMS.duplicate()
		"accessoires":
			return ACCESSORIES.duplicate()
		_:
			return []


## Maps a V2 hair/hat ID back to a Voxel-compatible ID when rendering in Voxel mode.
static func to_voxel_hair(id: String) -> String:
	return str(VOXEL_HAIR_ALIAS.get(id, id))


static func to_voxel_hat(id: String) -> String:
	return str(VOXEL_HAT_ALIAS.get(id, id))
