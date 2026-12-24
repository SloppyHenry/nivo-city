class_name WorkshopCatalog
extends RefCounted
## What the workshop offers: main groups, their sub-categories (each one field of the build
## plan, see [TuningRules]) and the choices for a car. Prices come from Rust
## ([method TuningRules.cost]); the camera view per sub-category from [member View].

## Where the workshop camera looks while a sub-category is open ([WorkshopStage]).
enum View { SCHRAEG, VORN, HINTEN, SEITE, RAD, DACH, INNEN, HAUBE, KOFFER }

const PAINT: Array[String] = [
	"#e23b4f",
	"#ffb43a",
	"#ffe14a",
	"#3fbf6a",
	"#22c7e8",
	"#3a5cff",
	"#7a3cff",
	"#ff2fd0",
	"#f2efe6",
	"#9a9aa4",
	"#2a2a33",
	"#111116",
]
const ACCENT: Array[String] = ["#f2efe6", "#111116", "#22e7ff", "#ff2fd0", "#ffe14a", "#7cff4f"]
const RIM: Array[String] = ["#c4c5c8", "#111116", "#d6a648", "#f2efe6", "#ff2fd0", "#22e7ff"]
const LIGHT: Array[String] = ["#fff6e0", "#cfefff", "#ffcf85", "#c8a0ff", "#9affd0"]
const GLOW: Array[String] = ["#ff2fd0", "#22e7ff", "#ffe14a", "#7cff4f", "#a05cff"]

## field, title, icon, view, kind (`farbe`, `stufe`, `teil`, `text`) and the step names.
const SUBS: Dictionary = {
	"lack": ["LACK", "paint", View.SCHRAEG, "farbe", PAINT],
	"finish":
	["FINISH", "finish", View.SCHRAEG, "stufe", ["MATT", "GLANZ", "METALLIC", "PERLMUTT"]],
	"vinyl":
	[
		"VINYLS",
		"vinyl",
		View.SEITE,
		"stufe",
		["KEINE", "RALLYE", "BLITZ", "FLAMMEN", "NIVO-LOGO", "PIXEL-CAMO"]
	],
	"vinyl_farbe": ["VINYL-FARBE", "paint", View.SEITE, "farbe", ACCENT],
	"felge": ["FELGEN", "rim", View.RAD, "teil", ["felge"]],
	"felge_farbe": ["FELGENFARBE", "rim", View.RAD, "farbe", RIM],
	"zoll": ["FELGENGRÖSSE", "size", View.RAD, "stufe", ["16″", "17″", "18″", "19″", "20″", "21″"]],
	"reifen": ["REIFENMISCHUNG", "tyre", View.RAD, "stufe", ["ECO", "ALLROUND", "SEMI-SLICK"]],
	"spoiler": ["SPOILER", "spoiler", View.HINTEN, "teil", ["spoiler"]],
	"bumper_vorn": ["BUMPER VORN", "skirt", View.VORN, "teil", ["bumper_vorn"]],
	"bumper_hinten": ["BUMPER HINTEN", "skirt", View.HINTEN, "teil", ["bumper_hinten"]],
	"schweller": ["SCHWELLER", "skirt", View.SEITE, "teil", ["schweller"]],
	"dachhutze": ["DACH", "spoiler", View.DACH, "teil", ["dachhutze"]],
	"haube": ["MOTORHAUBE", "spoiler", View.HAUBE, "teil", ["haube"]],
	"kotfluegel": ["KOTFLÜGEL", "skirt", View.SEITE, "teil", ["kotfluegel"]],
	"kofferraum": ["KOFFERRAUM", "avas", View.KOFFER, "teil", ["kofferraum"]],
	"ruecklicht": ["RÜCKLICHTER", "light", View.HINTEN, "teil", ["ruecklicht"]],
	"toenung": ["SCHEIBENTÖNUNG", "tint", View.SEITE, "stufe", ["KLAR", "LEICHT", "DUNKEL"]],
	"licht": ["SCHEINWERFER", "light", View.VORN, "farbe", LIGHT],
	"unterboden": ["UNTERBODEN-LICHT", "glow", View.SEITE, "farbe", GLOW],
	"kennzeichen": ["KENNZEICHEN", "plate", View.HINTEN, "text", []],
	"akku": ["AKKU", "bat", View.SCHRAEG, "stufe", ["52 kWh", "68 kWh", "85 kWh", "100 kWh"]],
	"motor":
	[
		"MOTOREN",
		"mot",
		View.SCHRAEG,
		"stufe",
		["1 × 150 kW", "1 × 220 kW", "2 × 180 kW", "3 × 200 kW"]
	],
	"antrieb": ["ANTRIEB", "drv", View.SCHRAEG, "stufe", ["FRONT", "HECK", "ALLRAD 4×4"]],
	"reku": ["REKUPERATION", "reku", View.SCHRAEG, "stufe", ["NORMAL", "ONE-PEDAL"]],
	"laden":
	["LADEANSCHLUSS", "charge", View.HINTEN, "stufe", ["11 kW AC", "150 kW DC", "350 kW DC"]],
	"fahrwerk": ["FAHRWERK", "susp", View.SEITE, "stufe", ["KOMFORT", "SPORT", "GEWINDE"]],
	"hoehe":
	[
		"HÖHE",
		"height",
		View.SEITE,
		"stufe",
		["−40 mm", "−30 mm", "−20 mm", "−10 mm", "SERIE", "+10 mm", "+20 mm", "+30 mm"]
	],
	"bremse": ["BREMSEN", "brake", View.RAD, "stufe", ["SERIE", "SPORT", "KERAMIK"]],
	"leichtbau": ["LEICHTBAU", "weight", View.SCHRAEG, "stufe", ["SERIE", "STUFE 1", "STUFE 2"]],
	"sound":
	[
		"SOUND < 30 KM/H",
		"avas",
		View.SCHRAEG,
		"stufe",
		["SUMMEN", "SCI-FI", "SYNTH", "BRUMMEN", "GLÖCKCHEN"]
	],
	"hupe": ["HUPE", "horn", View.VORN, "stufe", ["SERIE", "DOPPELTON", "MELODIE"]],
}
## Main groups: title, icon, sub-category fields.
const GROUPS: Array = [
	["LACK & VINYLS", "paint", ["lack", "finish", "vinyl", "vinyl_farbe"]],
	["FELGEN & REIFEN", "rim", ["felge", "felge_farbe", "zoll", "reifen"]],
	[
		"KAROSSERIE",
		"spoiler",
		[
			"spoiler",
			"bumper_vorn",
			"bumper_hinten",
			"schweller",
			"kotfluegel",
			"haube",
			"dachhutze",
			"kofferraum"
		]
	],
	["LICHT & SCHEIBEN", "light", ["licht", "ruecklicht", "unterboden", "toenung"]],
	["KENNZEICHEN", "plate", ["kennzeichen"]],
	["ANTRIEB", "mot", ["akku", "motor", "antrieb", "reku", "laden"]],
	["FAHRWERK & BREMSEN", "susp", ["fahrwerk", "hoehe", "bremse", "reifen", "leichtbau"]],
	["SOUND", "avas", ["sound", "hupe"]],
]
## Names of parts whose id says too little.
const PART_NAMES: Dictionary = {
	"nc_dachhutze_box": "DACHBOX",
	"nc_koffer_sound": "SOUNDANLAGE",
	"nc_koffer_led": "LED-BODEN",
	"part_nos_bottles": "NOS-FLASCHEN",
	"nc_rueck_band": "LICHTBAND",
	"nc_rueck_rauch": "RAUCHGLAS",
	"nc_haube_hutze": "LUFTHUTZE",
	"nc_dach_flugel": "FLÜGEL",
}


## Sub-category fields of group [param g] that [param typ] offers (parts only if they fit).
static func subs_of(g: int, typ: StringName) -> Array[String]:
	var out: Array[String] = []
	for field: String in GROUPS[g][2]:
		if SUBS[field][3] != "teil" or not CarParts.parts_for(typ, kinds(field)).is_empty():
			out.append(field)
	return out


static func kinds(field: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(SUBS[field][4])
	return out


## The choices of [param field] for [param typ]: [{wert, name, farbe}]; the first is factory.
static func choices(field: String, typ: StringName) -> Array[Dictionary]:
	var kind: String = SUBS[field][3]
	var out: Array[Dictionary] = []
	match kind:
		"farbe":
			if field != "lack":
				out.append({"wert": "", "name": "SERIE" if field != "unterboden" else "AUS"})
			for c: String in SUBS[field][4]:
				out.append({"wert": c, "name": "", "farbe": c})
		"stufe":
			var names: Array = SUBS[field][4]
			for i: int in names.size():
				out.append({"wert": i, "name": names[i]})
		"teil":
			out.append({"wert": "", "name": "SERIE"})
			for id: String in CarParts.parts_for(typ, kinds(field)):
				out.append({"wert": id, "name": part_name(id)})
	return out


## Readable name of part [param id]: `nc_heck_schwanenhals` -> `SCHWANENHALS`.
static func part_name(id: String) -> String:
	if PART_NAMES.has(id):
		return PART_NAMES[id]
	var words := id.split("_")
	var keep: Array[String] = []
	for w: String in words.slice(2 if words[0] == "nc" else 2):
		if w in ["f", "spoiler", "wheel", "bumper", "sideskirt", "roofscoop"]:
			continue
		keep.append(w)
	return " ".join(keep).to_upper() if not keep.is_empty() else id.to_upper()


## [param plan] with [param field] set to [param value].
static func with(plan: Dictionary, field: String, value: Variant) -> Dictionary:
	var out := plan.duplicate(true)
	out[field] = value
	return out
