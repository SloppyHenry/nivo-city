class_name CityCatalog
extends RefCounted
## Cities of the building catalog. The home city [constant HOME] comes from [BuildingCatalog];
## every other city is a file `resources/staedte/<city>.json`:
## `{"name": "Bonn", "tabs": {"Wahrzeichen": ["bonn_wahrzeichen"], …}}` (tab -> model groups).
## A new city only needs its JSON file and its groups under `assets/models/`.

const DIR := "res://resources/staedte/"
const HOME := "Neontal"

static var _defs := {}
static var _tabs := {}


## City names: [constant HOME] first, then the cities from [constant DIR], sorted.
static func cities() -> Array[String]:
	var out: Array[String] = []
	out.assign(_definitions().keys())
	out.sort()
	out.insert(0, HOME)
	return out


## All model groups that belong to a city file.
static func city_groups() -> Array[String]:
	var out: Array[String] = []
	for city: String in _definitions():
		var tabs: Dictionary = _definitions()[city]
		for tab: String in tabs:
			for g: Variant in tabs[tab]:
				if not out.has(str(g)):
					out.append(str(g))
	return out


## Tab -> sorted model keys of a city; [constant HOME] = [method BuildingCatalog.tabs].
static func tabs_of(city: String) -> Dictionary:
	if city == HOME:
		return BuildingCatalog.tabs()
	if not _tabs.has(city):
		_tabs[city] = tabs_from(_definitions().get(city, {}), BuildingCatalog.scan_keys())
	return _tabs[city]


## [tab_groups]: tab -> groups; tabs without an existing model are dropped.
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


## City name -> tab groups from all files in [constant DIR], read once.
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
