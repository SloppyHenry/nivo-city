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
const INCHES: Array[String] = ["16″", "17″", "18″", "19″", "20″", "21″", "22″", "23″", "24″"]
const RIM_KINDS: Array[String] = ["Serie", "Matt", "Glanz", "Chrom", "Zweifarbig"]
const FINISH: Array[String] = ["Matt", "Glanz", "Metallic", "Perlglanz", "Hochglanz", "Chrom"]
const VINYL: Array[String] = [
	"#f2efe6",
	"#111116",
	"#ff3b5c",
	"#ff8a1f",
	"#ffe14a",
	"#7cff4f",
	"#22e7ff",
	"#3a5cff",
	"#a45cff",
	"#ff2fd0"
]
const RIM: Array[String] = ["#c4c5c8", "#111116", "#d6a648", "#f2efe6", "#ff2fd0", "#22e7ff"]
const LIGHT: Array[String] = ["#fff6e0", "#cfefff", "#ffcf85", "#c8a0ff", "#9affd0"]
const GLOW: Array[String] = ["#ff2fd0", "#22e7ff", "#ffe14a", "#7cff4f", "#a05cff"]

## field, title, icon, view, kind (`farbe`, `stufe`, `teil`, `text`) and the step names.
const SUBS: Dictionary = {
	"lack": ["Lack", "paint", View.SCHRAEG, "farbe", PAINT],
	"finish": ["Finish", "finish", View.SCHRAEG, "stufe", FINISH],
	"lage_1": ["Lage 1", "vinyl", View.SEITE, "motiv", []],
	"farbe_1_1": ["1 · Hauptfarbe", "paint", View.SEITE, "farbe", VINYL],
	"farbe_1_2": ["1 · Zweitfarbe", "paint", View.SEITE, "farbe", VINYL],
	"farbe_1_3": ["1 · Kontur", "paint", View.SEITE, "farbe", VINYL],
	"lage_2": ["Lage 2", "vinyl", View.SEITE, "motiv", []],
	"farbe_2_1": ["2 · Hauptfarbe", "paint", View.SEITE, "farbe", VINYL],
	"farbe_2_2": ["2 · Zweitfarbe", "paint", View.SEITE, "farbe", VINYL],
	"farbe_2_3": ["2 · Kontur", "paint", View.SEITE, "farbe", VINYL],
	"lage_3": ["Lage 3", "vinyl", View.SEITE, "motiv", []],
	"farbe_3_1": ["3 · Hauptfarbe", "paint", View.SEITE, "farbe", VINYL],
	"farbe_3_2": ["3 · Zweitfarbe", "paint", View.SEITE, "farbe", VINYL],
	"farbe_3_3": ["3 · Kontur", "paint", View.SEITE, "farbe", VINYL],
	"felge": ["Felgen", "rim", View.RAD, "teil", ["felge"]],
	"felge_farbe": ["Felgenfarbe", "rim", View.RAD, "farbe", RIM],
	"felge_art": ["Ausführung", "rim", View.RAD, "stufe", RIM_KINDS],
	"felge_farbe2": ["Zweite Farbe", "rim", View.RAD, "farbe", RIM],
	"zoll": ["Felgengröße", "size", View.RAD, "stufe", INCHES],
	"reifen": ["Reifenmischung", "tyre", View.RAD, "stufe", ["Eco", "Allround", "Semi-Slick"]],
	"spoiler": ["Spoiler", "spoiler", View.HINTEN, "teil", ["spoiler"]],
	"bumper_vorn": ["Bumper vorn", "skirt", View.VORN, "teil", ["bumper_vorn"]],
	"bumper_hinten": ["Bumper hinten", "skirt", View.HINTEN, "teil", ["bumper_hinten"]],
	"schweller": ["Schweller", "skirt", View.SEITE, "teil", ["schweller"]],
	"dachhutze": ["Dach", "spoiler", View.DACH, "teil", ["dachhutze"]],
	"haube": ["Motorhaube", "spoiler", View.HAUBE, "teil", ["haube"]],
	"kotfluegel": ["Kotflügel", "skirt", View.SEITE, "teil", ["kotfluegel"]],
	"kofferraum": ["Kofferraum", "avas", View.KOFFER, "teil", ["kofferraum"]],
	"ruecklicht": ["Rücklichter", "light", View.HINTEN, "teil", ["ruecklicht"]],
	"toenung": ["Scheibentönung", "tint", View.SEITE, "stufe", ["Klar", "Leicht", "Dunkel"]],
	"licht": ["Scheinwerfer", "light", View.VORN, "farbe", LIGHT],
	"unterboden": ["Unterboden-Licht", "glow", View.SEITE, "farbe", GLOW],
	"kennzeichen": ["Kennzeichen", "plate", View.HINTEN, "text", []],
	"akku": ["Akku", "bat", View.SCHRAEG, "stufe", ["52 kWh", "68 kWh", "85 kWh", "100 kWh"]],
	"motor":
	[
		"Motoren",
		"mot",
		View.SCHRAEG,
		"stufe",
		["1 × 150 kW", "1 × 220 kW", "2 × 180 kW", "3 × 200 kW"]
	],
	"antrieb": ["Antrieb", "drv", View.SCHRAEG, "stufe", ["Front", "Heck", "Allrad 4×4"]],
	"reku": ["Rekuperation", "reku", View.SCHRAEG, "stufe", ["Normal", "One-Pedal"]],
	"laden":
	["Ladeanschluss", "charge", View.HINTEN, "stufe", ["11 kW AC", "150 kW DC", "350 kW DC"]],
	"fahrwerk": ["Fahrwerk", "susp", View.SEITE, "stufe", ["Komfort", "Sport", "Gewinde"]],
	"hoehe":
	[
		"Höhe",
		"height",
		View.SEITE,
		"stufe",
		["−40 mm", "−30 mm", "−20 mm", "−10 mm", "Serie", "+10 mm", "+20 mm", "+30 mm"]
	],
	"bremse": ["Bremsen", "brake", View.RAD, "stufe", ["Serie", "Sport", "Keramik"]],
	"leichtbau": ["Leichtbau", "weight", View.SCHRAEG, "stufe", ["Serie", "Stufe 1", "Stufe 2"]],
	"sound":
	[
		"Sound < 30 km/h",
		"avas",
		View.SCHRAEG,
		"stufe",
		["Summen", "Sci-Fi", "Synth", "Brummen", "Glöckchen"]
	],
	"hupe": ["Hupe", "horn", View.VORN, "stufe", ["Serie", "Doppelton", "Melodie"]],
}
## Main groups: title, icon, sub-category fields.
const GROUPS: Array = [
	["Lack", "paint", ["lack", "finish"]],
	["Vinyls", "vinyl", []],
	[
		"Felgen & Reifen",
		"rim",
		["felge", "felge_art", "felge_farbe", "felge_farbe2", "zoll", "reifen"]
	],
	[
		"Karosserie",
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
	["Licht & Scheiben", "light", ["licht", "ruecklicht", "unterboden", "toenung"]],
	["Kennzeichen", "plate", ["kennzeichen"]],
	["Antrieb", "mot", ["akku", "motor", "antrieb", "reku", "laden"]],
	["Fahrwerk & Bremsen", "susp", ["fahrwerk", "hoehe", "bremse", "reifen", "leichtbau"]],
	["Sound", "avas", ["sound", "hupe"]],
]
## Names of parts whose id says too little.
const PART_NAMES: Dictionary = {
	"nc_dachhutze_box": "Dachbox",
	"nc_koffer_sound": "Soundanlage",
	"nc_koffer_led": "LED-Boden",
	"part_nos_bottles": "NOS-Flaschen",
	"nc_rueck_band": "Lichtband",
	"nc_rueck_rauch": "Rauchglas",
	"nc_haube_hutze": "Lufthutze",
	"nc_dach_flugel": "Flügel",
}

## Names of the parts that have their own ([method TuningRules.parts]).
static var _named: Dictionary = {}


## Sub-category fields of group [param g] that [param typ] offers (parts only if they fit); the
## vinyls depend on the layers of [param plan].
static func subs_of(g: int, typ: StringName, plan: Dictionary = {}) -> Array[String]:
	if (GROUPS[g][2] as Array).is_empty():
		return WorkshopLayers.fields(plan)
	var out: Array[String] = []
	for field: String in GROUPS[g][2]:
		if field == "felge_farbe2" and int(plan.get("felge_art", 0)) != CarRims.TWO_TONE:
			continue
		if SUBS[field][3] != "teil" or not CarParts.parts_for(typ, kinds(field)).is_empty():
			out.append(field)
	return out


static func kinds(field: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(SUBS[field][4])
	return out


## The choices of [param field] for [param typ]: [{wert, name, farbe}]; the first is factory.
## Colours end with the freely mixed one (`frei`), which has no value of its own.
static func choices(field: String, typ: StringName) -> Array[Dictionary]:
	var kind: String = SUBS[field][3]
	var out: Array[Dictionary] = []
	match kind:
		"farbe":
			if field != "lack":
				out.append({"wert": "", "name": first_name(field)})
			for c: String in SUBS[field][4]:
				out.append({"wert": c, "name": "", "farbe": c})
			out.append({"wert": null, "name": "Eigene Farbe", "frei": true})
		"stufe":
			var names: Array = SUBS[field][4]
			var most := TuningRules.biggest_rim(typ) + 1 if field == "zoll" else names.size()
			for i: int in most:
				out.append({"wert": i, "name": names[i]})
		"teil":
			out.append({"wert": "", "name": "Serie"})
			for id: String in CarParts.parts_for(typ, kinds(field)):
				out.append({"wert": id, "name": part_name(id)})
	return out


## Readable name of part [param id]: `nc_heck_schwanenhals` -> `Schwanenhals`.
static func part_name(id: String) -> String:
	if PART_NAMES.has(id):
		return PART_NAMES[id]
	if _named.is_empty():
		for part: Dictionary in TuningRules.parts():
			_named[str(part["id"])] = VinylList.named(part)
	if _named.has(id):
		return _named[id]
	var words := id.split("_")
	var keep: Array[String] = []
	for w: String in words.slice(2 if words[0] == "nc" else 2):
		if w in ["f", "spoiler", "wheel", "bumper", "sideskirt", "roofscoop"]:
			continue
		keep.append(w)
	var shown: PackedStringArray = []
	for w: String in keep if not keep.is_empty() else id.split("_"):
		shown.append(w.to_upper() if w.length() < 3 else w.capitalize())
	return " ".join(shown)


static func first_name(field: String) -> String:
	if WorkshopLayers.handles(field):
		return "Original"
	return "Aus" if field == "unterboden" else "Serie"


## What [param field] is set to in [param plan].
static func value(plan: Dictionary, field: String) -> Variant:
	return WorkshopLayers.value(plan, field) if WorkshopLayers.handles(field) else plan.get(field)


## [param plan] with [param field] set to [param to].
static func with(plan: Dictionary, field: String, to: Variant) -> Dictionary:
	if WorkshopLayers.handles(field):
		return WorkshopLayers.with(plan, field, to)
	var out := plan.duplicate(true)
	out[field] = to
	return out
