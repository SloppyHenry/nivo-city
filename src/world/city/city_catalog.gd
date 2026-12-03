class_name CityCatalog
extends RefCounted
## Städte des Gebäude-Katalogs. Die Heimatstadt [constant HOME] kommt aus [BuildingCatalog];
## jede weitere Stadt ist eine Datei `resources/staedte/<stadt>.json`:
## `{"name": "Bonn", "tabs": {"Wahrzeichen": ["bonn_wahrzeichen"], …}}` (Tab -> Modell-Gruppen).
## Eine neue Stadt braucht nur ihre JSON-Datei und ihre Gruppen unter `assets/models/`.

const DIR := "res://resources/staedte/"
const HOME := "Neontal"

static var _defs := {}
static var _tabs := {}


## Stadtnamen: [constant HOME] zuerst, dann die Städte aus [constant DIR], sortiert.
static func cities() -> Array[String]:
	var out: Array[String] = []
	out.assign(_definitions().keys())
	out.sort()
	out.insert(0, HOME)
	return out


## Alle Modell-Gruppen, die zu einer Stadt-Datei gehören.
static func city_groups() -> Array[String]:
	var out: Array[String] = []
	for city: String in _definitions():
		var tabs: Dictionary = _definitions()[city]
		for tab: String in tabs:
			for g: Variant in tabs[tab]:
				if not out.has(str(g)):
					out.append(str(g))
	return out


## Tab -> sortierte Modell-Keys einer Stadt; [constant HOME] = [method BuildingCatalog.tabs].
static func tabs_of(city: String) -> Dictionary:
	if city == HOME:
		return BuildingCatalog.tabs()
	if not _tabs.has(city):
		_tabs[city] = tabs_from(_definitions().get(city, {}), BuildingCatalog.scan_keys())
	return _tabs[city]


## [tab_groups]: Tab -> Gruppen; Tabs ohne vorhandenes Modell fallen weg.
static func tabs_from(tab_groups: Dictionary, all_keys: Array[String]) -> Dictionary:
	var out := {}
	for tab: String in tab_groups:
		var keys: Array[String] = []
		for key: String in all_keys:
			if (tab_groups[tab] as Array).has(key.get_slice("/", 0)):
				keys.append(key)
		if not keys.is_empty():
			keys.sort()
			out[tab] = keys
	return out


## Stadtname -> Tab-Gruppen aus allen Dateien in [constant DIR], einmal gelesen.
static func _definitions() -> Dictionary:
	if not _defs.is_empty() or not DirAccess.dir_exists_absolute(DIR):
		return _defs
	for file: String in DirAccess.get_files_at(DIR):
		if file.get_extension() != "json":
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + file))
		if not data is Dictionary or not (data as Dictionary).get("tabs") is Dictionary:
			push_warning("Stadt-Datei ungültig: " + file)
			continue
		var d: Dictionary = data
		_defs[str(d.get("name", file.get_basename()))] = d["tabs"]
	return _defs
