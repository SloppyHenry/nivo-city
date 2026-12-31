class_name HouseCatalog
extends RefCounted
## Build mode building catalog: models per district (area) from [BuildingCatalog], read once
## and cached.

static var _tabs := {}


## District name → sorted model keys.
static func tabs() -> Dictionary:
	if _tabs.is_empty():
		_tabs = BuildingCatalog.tabs()
	return _tabs


## Alle Viertel-Namen, sortiert.
static func quarters() -> Array[String]:
	var out: Array[String] = []
	out.assign(tabs().keys())
	out.sort()
	return out


## Models of a district; unknown district: all models.
static func keys_of(quarter: String) -> Array[String]:
	var out: Array[String] = []
	if tabs().has(quarter):
		out.assign(tabs()[quarter])
		return out
	for q: String in tabs():
		for k: String in tabs()[q]:
			if not out.has(k):
				out.append(k)
	return out


## Models that filling a block or strip may draw: [method keys_of] without the pubs, bars and
## clubs, which need a terrace, a corner or the bank and are placed by hand ([NightlifeModels]),
## and without the rides ([RideModel]).
static func fill_keys(quarter: String) -> Array[String]:
	return keys_of(quarter).filter(func(k: String) -> bool: return not by_hand(k))


## Whether [param key] is only placed by hand, never drawn to fill something.
static func by_hand(key: String) -> bool:
	return NightlifeModels.TERRACE_M.has(key) or key.begins_with(RideModel.GROUP)


## Model → Rect2 (footprint) for [keys].
static func rects_of(keys: Array[String]) -> Dictionary:
	var out := {}
	for k: String in keys:
		out[k] = BuildingAssets.rect(k)
	return out


## Cities of the catalog ([CityCatalog]), home city first.
static func cities() -> Array[String]:
	return CityCatalog.cities()


## Tabs of a city in display order.
static func tabs_in(city: String) -> Array[String]:
	if city == CityCatalog.HOME:
		return quarters()
	var out: Array[String] = []
	out.assign(CityCatalog.tabs_of(city).keys())
	return out


## Models of a city tab; in the home city like [method keys_of].
static func keys_in(city: String, tab: String) -> Array[String]:
	if city == CityCatalog.HOME:
		return keys_of(tab)
	var out: Array[String] = []
	out.assign(CityCatalog.tabs_of(city).get(tab, []))
	return out
