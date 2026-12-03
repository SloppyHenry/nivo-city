class_name HouseCatalog
extends RefCounted
## Gebäude-Katalog des Bau-Modus: Modelle je Viertel (Gebiet) aus [BuildingCatalog], einmal
## gelesen und gemerkt.

static var _tabs := {}


## Viertel-Name → sortierte Modell-Schlüssel.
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


## Modelle eines Viertels; unbekanntes Viertel: alle Modelle.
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


## Modell → Rect2 (Grundfläche) für [keys].
static func rects_of(keys: Array[String]) -> Dictionary:
	var out := {}
	for k: String in keys:
		out[k] = BuildingAssets.rect(k)
	return out


## Städte des Katalogs ([CityCatalog]), Heimatstadt zuerst.
static func cities() -> Array[String]:
	return CityCatalog.cities()


## Tabs einer Stadt in Anzeigereihenfolge.
static func tabs_in(city: String) -> Array[String]:
	if city == CityCatalog.HOME:
		return quarters()
	var out: Array[String] = []
	out.assign(CityCatalog.tabs_of(city).keys())
	return out


## Modelle eines Tabs einer Stadt; in der Heimatstadt wie [method keys_of].
static func keys_in(city: String, tab: String) -> Array[String]:
	if city == CityCatalog.HOME:
		return keys_of(tab)
	var out: Array[String] = []
	out.assign(CityCatalog.tabs_of(city).get(tab, []))
	return out
