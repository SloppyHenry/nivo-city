class_name BuildingCatalog
extends RefCounted
## Catalog tabs of the building editor: models ("group/model") per city area,
## as [CityModelLists] and [CityQuarters] assign them. Other building GLBs
## go into [constant OTHER]; plants, street furniture and roof parts are missing.

const MODELS_DIR := "res://assets/models/"
const DECOR_GROUPS: Array[String] = [
	"baeume",
	"blumen",
	"buesche",
	"gras",
	"park",
	"plaetze",
	"strasse",
	"dachbausatz",
	"fahrzeuge",
	"busse",
	"props",
	"bildschirme",
	"pflanzen",
	"kleinkram",
	"garten",
	"baustelle",
	"bahnmoebel",
]
const OTHER := "WEITERE"


## Tab-Name -> sortierte Keys.
static func tabs() -> Dictionary:
	var city_groups := CityCatalog.city_groups()
	var keys: Array[String] = []
	for key: String in scan_keys():
		# A home version comes from its shop, by place or by hand ([HouseStand]).
		if not city_groups.has(key.get_slice("/", 0)) and HouseKind.stem(key) == key:
			keys.append(key)
	return tabs_from(known_lists(), keys)


## [lists]: area -> keys; only keys from [all_keys], the rest (without decoration) in [constant OTHER].
static func tabs_from(lists: Array[Dictionary], all_keys: Array[String]) -> Dictionary:
	var out := {}
	var used := {}
	for d: Dictionary in lists:
		for area: String in d:
			for key: String in d[area]:
				if not all_keys.has(key):
					continue
				if not out.has(area):
					out[area] = [] as Array[String]
				if not (out[area] as Array[String]).has(key):
					(out[area] as Array[String]).append(key)
				used[key] = true
	var rest: Array[String] = []
	for key: String in all_keys:
		if not used.has(key) and not DECOR_GROUPS.has(key.get_slice("/", 0)):
			rest.append(key)
	if not rest.is_empty():
		out[OTHER] = rest
	for area: String in out:
		(out[area] as Array[String]).sort()
	return out


## Assignments from the city lists (blocks, block interior, landmarks, anchors).
static func known_lists() -> Array[Dictionary]:
	var fixed := {}
	for key: String in CityModelLists.FIXED:
		_add(fixed, str(CityModelLists.FIXED[key][2]), key)
	var anchors := {}
	for q: Dictionary in CityQuarters.QUARTERS:
		for key: String in q.get("anchors", []):
			_add(anchors, str(q["area"]), key)
	return [
		CityModelLists.AREA_MODELS,
		CityModelLists.LANDMARKS,
		CityModelLists.INNER_MODELS,
		fixed,
		anchors,
		NightlifeModels.AREAS,
		ParkingModels.area(),
	]


static func _add(d: Dictionary, area: String, key: String) -> void:
	if not d.has(area):
		d[area] = []
	(d[area] as Array).append(key)


## All GLBs under [dir] as keys (also in the export, where only `.import` exists).
static func scan_keys(dir: String = MODELS_DIR) -> Array[String]:
	var out: Array[String] = []
	for group: String in DirAccess.get_directories_at(dir):
		if BuildingAssets.is_figure_group(group):
			continue
		for file: String in DirAccess.get_files_at(dir + group):
			var name := file.trim_suffix(".import")
			if name.ends_with(".glb"):
				var key := group + "/" + name.get_basename()
				if not out.has(key) and not ParkingModels.is_part(key):
					out.append(key)
	out.sort()
	return out


## Catalog categories in display order.
const CATEGORIES: Array[String] = [
	"Wohnen",
	"Gewerbe",
	"Hochhaus",
	"Industrie",
	"Öffentlich",
	"Wahrzeichen",
	ParkingModels.CATEGORY,
	"Sonstiges",
]
## Group (folder) -> category; special cases are in [constant CATEGORY_OF_KEY].
const CATEGORY_OF_GROUP := {
	"haeuser": "Wohnen",
	"altstadt": "Wohnen",
	"slums": "Wohnen",
	"hinterhoefe": "Wohnen",
	"bahnhofsviertel": "Gewerbe",
	"stadtbauten": "Gewerbe",
	"kulturmeile": "Gewerbe",
	"hochhaeuser": "Hochhaus",
	"wolkenkratzer": "Hochhaus",
	"industrie": "Industrie",
	"werkviertel": "Industrie",
	"wahrzeichen": "Wahrzeichen",
	"oeffentlich": "Öffentlich",
	"broadway": "Sonstiges",
	"bonn_wahrzeichen": "Wahrzeichen",
	"bonn_kirchen": "Öffentlich",
	"bonn_villen": "Wohnen",
	"bonn_kleinbau": "Sonstiges",
	"bonn_wahrzeichen2": "Wahrzeichen",
	"bonn_wahrzeichen_p2": "Wahrzeichen",
	"koeln_wahrzeichen": "Wahrzeichen",
	"koeln_kirchen": "Öffentlich",
	"villen": "Wohnen",
	"chinatown": "Gewerbe",
	"koreatown": "Gewerbe",
	"little_italy": "Gewerbe",
	"laeden": "Gewerbe",
	"vergnuegen": "Gewerbe",
	"unterwelt": "Gewerbe",
	"freizeit": "Öffentlich",
	"aemter": "Öffentlich",
	"campus": "Öffentlich",
	"arbeit": "Industrie",
	"hafen": "Industrie",
	"weltwahrzeichen": "Wahrzeichen",
	"bruecke": "Wahrzeichen",
	"justiz": "Öffentlich",
	"wachen": "Öffentlich",
	"flughafen": "Öffentlich",
	"kraftwerk": "Industrie",
	"ruine": "Industrie",
	"fahrgeschaefte": "Öffentlich",
	"fahrzeughandel": "Gewerbe",
	"nachtleben": "Gewerbe",
	"ortsbau": "Wohnen",
	ParkingModels.GROUP: ParkingModels.CATEGORY,
}
const CATEGORY_OF_KEY := {
	"ortsbau/einzelgarage_kurz": "Sonstiges",
	"ortsbau/flachbau_kita": "Öffentlich",
	"haeuser/stadthaus_laden": "Gewerbe",
	"hinterhoefe/garage_box": "Gewerbe",
	"hinterhoefe/werkhof": "Industrie",
	"stadtbauten/halle_kuehl": "Industrie",
	"stadtbauten/halle_werkstatt": "Industrie",
	"stadtbauten/lagerhalle": "Industrie",
	"stadtbauten/gruenderzeit": "Wohnen",
	"stadtbauten/altbau_eck": "Wohnen",
	"hochhaeuser/mt_wohn": "Wohnen",
	"hochhaeuser/mt_loft": "Wohnen",
	"hochhaeuser/wohnturm": "Wohnen",
	"kulturmeile/kunstschule": "Öffentlich",
	"kulturmeile/rathaus_klein": "Öffentlich",
	"kulturmeile/theater": "Öffentlich",
	"kulturmeile/oper_klein": "Öffentlich",
	"kulturmeile/galerie": "Öffentlich",
}
## Words in file names with umlauts or ß for display.
const UMLAUTS := {
	"baecker": "Bäcker",
	"buero": "Büro",
	"gruenderzeit": "Gründerzeit",
	"kuehl": "Kühl",
	"kuehlturm": "Kühlturm",
	"giesserei": "Gießerei",
	"rohrbruecke": "Rohrbrücke",
	"garkueche": "Gärküche",
	"huette": "Hütte",
	"kurfuerstliches": "Kurfürstliches",
	"muenster": "Münster",
	"muellhaus": "Müllhaus",
	"gewaechshaus": "Gewächshaus",
	"wartehaeuschen": "Wartehäuschen",
	"gefaengnis": "Gefängnis",
}

## Area name prefixes with umlauts (names in code are without umlauts).
const AREA_UMLAUTS := {"Brueck": "Brück", "Sued": "Süd", "Tuer": "Tür"}


static func category_of(key: String) -> String:
	if CATEGORY_OF_KEY.has(key):
		return str(CATEGORY_OF_KEY[key])
	if key.begins_with("broadway/werbetafel"):
		return "Gewerbe"
	return str(CATEGORY_OF_GROUP.get(key.get_slice("/", 0), "Sonstiges"))


## Corner buildings (fit at street corners): "…eck…" in the name.
static func is_corner(key: String) -> bool:
	return key.get_slice("/", 1).contains("eck")


## Display name: "altstadt/haus_erker" -> "Haus Erker", "stadtbauten/buero_mittel" -> "Büro Mittel".
static func label_of(key: String) -> String:
	var known: String = AirportModels.NAMES.get(key, ParkingModels.NAMES.get(key, ""))
	return known if not known.is_empty() else display_words(key.get_slice("/", 1))


## "buero_mittel" -> "Büro Mittel".
static func display_words(raw: String) -> String:
	var words: Array[String] = []
	for w: String in raw.to_lower().trim_prefix("bld_").split("_"):
		words.append(str(UMLAUTS[w]) if UMLAUTS.has(w) else w.capitalize())
	return " ".join(words)


## Area name: "BRUECKENVIERTEL" -> "Brückenviertel", "INDUSTRIE_OST" -> "Industrie Ost".
static func area_label(area: String) -> String:
	var words: Array[String] = []
	for w: String in area.split("_"):
		var t := w.capitalize()
		for raw: String in AREA_UMLAUTS:
			if t.begins_with(raw):
				t = str(AREA_UMLAUTS[raw]) + t.trim_prefix(raw)
		words.append(t)
	return " ".join(words)


## Categories, readable names and area names for [param tabs] for the editor.
static func names_for(tabs: Dictionary) -> Dictionary:
	var kat := {}
	var namen := {}
	var gebiete := {}
	for area: String in tabs:
		gebiete[area] = area_label(area)
		for key: String in tabs[area]:
			kat[key] = category_of(key)
			namen[key] = label_of(key)
	return {"kategorien": kat, "namen": namen, "gebiete": gebiete, "kategorie_liste": CATEGORIES}
