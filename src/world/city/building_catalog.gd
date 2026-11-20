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
	return tabs_from(known_lists(), scan_keys())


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
		for file: String in DirAccess.get_files_at(dir + group):
			var name := file.trim_suffix(".import")
			if name.ends_with(".glb"):
				var key := group + "/" + name.get_basename()
				if not out.has(key):
					out.append(key)
	out.sort()
	return out


## Anzeigename: "hochhaeuser/buero_glas" -> "Buero Glas".
static func label_of(key: String) -> String:
	return key.get_slice("/", 1).replace("_", " ").capitalize()
