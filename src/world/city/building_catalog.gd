class_name BuildingCatalog
extends RefCounted
## Katalog-Tabs des Gebäude-Editors: Modelle ("gruppe/modell") je Stadtgebiet,
## wie [CityModelLists] und [CityQuarters] sie zuordnen. Übrige Gebäude-GLBs
## landen in [constant OTHER]; Pflanzen, Straßenmöbel und Dachteile fehlen.

const MODELS_DIR := "res://assets/models/"
const DECOR_GROUPS: Array[String] = [
	"baeume", "blumen", "buesche", "gras", "park", "plaetze", "strasse", "dachbausatz"
]
const OTHER := "WEITERE"


## Tab-Name -> sortierte Keys.
static func tabs() -> Dictionary:
	var city_groups := CityCatalog.city_groups()
	var keys: Array[String] = []
	for key: String in scan_keys():
		if not city_groups.has(key.get_slice("/", 0)):
			keys.append(key)
	return tabs_from(known_lists(), keys)


## [lists]: Gebiet -> Keys; nur Keys aus [all_keys], Rest (ohne Deko) in [constant OTHER].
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


## Zuordnungen aus den Stadt-Listen (Blöcke, Blockinneres, Wahrzeichen, Anker).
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
	]


static func _add(d: Dictionary, area: String, key: String) -> void:
	if not d.has(area):
		d[area] = []
	(d[area] as Array).append(key)


## Alle GLBs unter [dir] als Keys (auch im Export, wo nur `.import` liegt).
static func scan_keys(dir: String = MODELS_DIR) -> Array[String]:
	var out: Array[String] = []
	for group: String in DirAccess.get_directories_at(dir):
		if group == BuildingAssets.FIGURE_GROUP:
			continue
		for file: String in DirAccess.get_files_at(dir + group):
			var name := file.trim_suffix(".import")
			if name.ends_with(".glb"):
				var key := group + "/" + name.get_basename()
				if not out.has(key):
					out.append(key)
	out.sort()
	return out


## Kategorien des Katalogs in Anzeigereihenfolge.
const CATEGORIES: Array[String] = [
	"Wohnen", "Gewerbe", "Hochhaus", "Industrie", "Öffentlich", "Wahrzeichen", "Sonstiges"
]
## Gruppe (Ordner) -> Kategorie; Einzelfälle stehen in [constant CATEGORY_OF_KEY].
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
}
const CATEGORY_OF_KEY := {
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
## Wörter im Dateinamen mit Umlaut oder ß für die Anzeige.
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
}

## Gebietsnamen-Anfänge mit Umlaut (Namen im Code ohne Umlaut).
const AREA_UMLAUTS := {"Brueck": "Brück", "Sued": "Süd", "Tuer": "Tür"}


static func category_of(key: String) -> String:
	if CATEGORY_OF_KEY.has(key):
		return str(CATEGORY_OF_KEY[key])
	if key.begins_with("broadway/werbetafel"):
		return "Gewerbe"
	return str(CATEGORY_OF_GROUP.get(key.get_slice("/", 0), "Sonstiges"))


## Eckgebäude (passen an Straßenecken): "…eck…" im Namen.
static func is_corner(key: String) -> bool:
	return key.get_slice("/", 1).contains("eck")


## Anzeigename: "altstadt/haus_erker" -> "Haus Erker", "stadtbauten/buero_mittel" -> "Büro Mittel".
static func label_of(key: String) -> String:
	return display_words(key.get_slice("/", 1))


## "buero_mittel" -> "Büro Mittel".
static func display_words(raw: String) -> String:
	var words: Array[String] = []
	for w: String in raw.to_lower().split("_"):
		words.append(str(UMLAUTS[w]) if UMLAUTS.has(w) else w.capitalize())
	return " ".join(words)


## Gebietsname: "BRUECKENVIERTEL" -> "Brückenviertel", "INDUSTRIE_OST" -> "Industrie Ost".
static func area_label(area: String) -> String:
	var words: Array[String] = []
	for w: String in area.split("_"):
		var t := w.capitalize()
		for raw: String in AREA_UMLAUTS:
			if t.begins_with(raw):
				t = str(AREA_UMLAUTS[raw]) + t.trim_prefix(raw)
		words.append(t)
	return " ".join(words)


## Kategorien, lesbare Namen und Gebietsnamen zu [param tabs] für den Editor.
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
