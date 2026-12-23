class_name AvatarLabels
extends RefCounted
## Display names (assets/models/menschen/namen.json, checked by hand).

const CATEGORIES: Dictionary = {
	"koerper": "Körper",
	"kopf": "Kopf",
	"gesicht": "Gesicht",
	"haare": "Haare",
	"outfit": "Outfit",
	"oberteil": "Oberteil",
	"jacke": "Jacke",
	"hose": "Hose",
	"schuhe": "Schuhe",
	"accessoires": "Accessoires",
}
const COLOR_NAMES: Dictionary = {
	"haut": "Hautton",
	"haar": "Haarfarbe",
	"oberteil": "Oberteil",
	"unterteil": "Hose",
	"jacke": "Jacke / Akzent",
	"schuhe": "Schuhe / Gürtel",
	"kopfbedeckung": "Kopfbedeckung",
	"gehaeuse": "Gehäuse",
	"neon": "Neon-Akzent",
	"gesicht": "Bildschirmfarbe",
}

## Names of work clothes and NivopixelV2 (3D) parts not covered by namen.json.
const WORK_NAMES: Dictionary = {
	"sturmhaube": "Sturmhaube",
	"maske": "Maske",
	"helm": "Bauhelm",
	"bauhelm": "Bauhelm",
	"polizeimuetze": "Polizeimütze",
	"kochmuetze": "Kochmütze",
	"krone": "Krone",
	"zylinder": "Zylinder",
	"filzhut": "Filzhut",
	"stacheln": "Stacheln",
	"iro": "Irokese",
	"zopf": "Zopf",
	"uniformjacke": "Uniformjacke",
	"sakko": "Sakko",
	"robe": "Robe",
	"warnweste": "Warnweste",
	"feuerwehrjacke": "Feuerwehrjacke",
	"overall": "Overall",
	"handschuhe": "Handschuhe",
	"kuriertasche": "Kuriertasche",
	"besen": "Besen",
	"tablett": "Tablett",
	"pfannenwender": "Pfannenwender",
	"rucksack": "Rucksack",
	"aktentasche": "Aktentasche",
	"kaffeebecher": "Kaffeebecher",
	"regenschirm": "Regenschirm",
	"ohrringe": "Ohrringe",
	"hoergeraet": "Hörgerät",
	"uhr_led": "LED-Uhr",
	"antenne": "Antenne",
	"tauchermaske": "Tauchermaske",
	"schnorchel": "Schnorchel",
	"tauchflasche": "Tauchflasche",
	"flossen": "Flossen",
	"tauchlampe": "Taucherlampe",
	"unterwasser_scooter": "Unterwasser-Scooter",
}
const V2_OUTFIT_NAMES: Dictionary = {
	"casual_m": "Casual 1 (M)",
	"casual_f": "Casual 1 (W)",
	"casual2_m": "Casual 2 (M)",
	"casual2_f": "Casual 2 (W)",
	"casual3_m": "Casual 3 (M)",
	"casual3_f": "Casual 3 (W)",
	"suit_m": "Anzug (M)",
	"suit_f": "Anzug (W)",
	"classy_m": "Elegant (M)",
	"classy_f": "Elegant (W)",
	"worker_m": "Arbeiter (M)",
	"worker_f": "Arbeiter (W)",
	"strassenfeger": "Straßenfeger",
	"chef_m": "Koch (M)",
	"chef_f": "Koch (W)",
	"pommes_koch": "Pommes-Koch",
	"doctor_m": "Arzt (M)",
	"doctor_f": "Ärztin (W)",
	"soldier_m": "Einsatz (M)",
	"soldier_f": "Einsatz (W)",
	"ninja_m": "Ninja (M)",
	"ninja_f": "Ninja (W)",
	"bade_shorts": "Badeshorts",
	"bade_boardshorts": "Boardshorts",
	"bade_schwimmhose": "Schwimmhose",
	"bikini_sport": "Sport-Bikini",
	"bikini_neckholder": "Neckholder-Bikini",
	"bikini_tankini": "Tankini",
	"badeanzug_klassisch": "Badeanzug",
	"badeanzug_sport": "Sportbadeanzug",
	"badeanzug_streifen": "Ringel-Badeanzug",
	"neopren_lang": "Taucheranzug",
	"neopren_kurz": "Taucheranzug kurz",
	"uv_shirt": "UV-Shirt",
}
const V2_FORM_NAMES: Dictionary = {
	"mittel_kurvig": "Normal",
	"athletisch": "Athletisch",
	"gross_breit": "Groß & breit",
	"gross_schlank": "Groß & schlank",
	"klein_kraeftig": "Klein & kräftig",
	"rund_gemuetlich": "Gemütlich",
	"jugend": "Jugend",
	"kind": "Kind",
	"senior": "Senior",
	"stilisiert": "Stilisiert",
}

static var _names: Dictionary = {}


static func option(slot: String, id: String) -> String:
	if _names.is_empty():
		var data: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://assets/models/menschen/namen.json")
		)
		_names = data if data is Dictionary else {"_": {}}
	if slot == "haare":
		var parts: PackedStringArray = id.rsplit("_", true, 1)
		if parts.size() == 2:
			var hair: String = option("frisur", parts[0])
			return (
				hair
				if parts[1] == "keine"
				else "%s + %s" % [hair, option("kopfbedeckung", parts[1])]
			)
	if slot == "kopfbedeckung" and id == "keine":
		return "Keine"
	if slot == "outfit":
		return str(V2_OUTFIT_NAMES.get(id, id.capitalize()))
	if slot == "form":
		return str(V2_FORM_NAMES.get(id, id.capitalize()))
	var fallback: String = WORK_NAMES.get(id, id.capitalize())
	return str((_names.get(slot, {}) as Dictionary).get(id, fallback))
