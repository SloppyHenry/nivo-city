class_name IndustryBusinesses
extends RefCounted
## Industrie mit Logik (P6): jeder Block in einem Industriegebiet ist ein
## Betrieb (Containerterminal, Tanklager, Spedition, Kühlhaus, Schrottplatz,
## Werk) und bekommt nur dessen Modelle, statt einer bunten Mischung. Welcher
## Betrieb, hängt fest an der Blockmitte. Außerhalb der Industrie gelten
## [constant CityModelLists.AREA_MODELS] und [constant CityModelLists.INNER_MODELS].

## Betrieb -> [Modelle an der Blockkante, Modelle im Blockinneren].
const BUSINESSES: Dictionary = {
	"terminal":
	[
		["industrie/containerstapel", "industrie/portalkran", "industrie/lkw_umschlag"],
		["industrie/containerstapel", "industrie/portalkran"],
	],
	"tanklager":
	[
		["industrie/tanklager", "stadtbauten/halle_werkstatt"],
		["industrie/tanklager", "hinterhoefe/garage_box"],
	],
	"spedition":
	[
		["stadtbauten/lagerhalle", "industrie/lkw_umschlag"],
		["industrie/lkw_umschlag", "hinterhoefe/garage_box"],
	],
	"kuehlhaus":
	[
		["stadtbauten/halle_kuehl", "industrie/lkw_umschlag"],
		["stadtbauten/halle_kuehl", "hinterhoefe/garage_box"],
	],
	"schrottplatz":
	[
		["industrie/schrottplatz", "stadtbauten/halle_werkstatt"],
		["industrie/schrottplatz", "hinterhoefe/werkhof"],
	],
	"werk":
	[
		["stadtbauten/halle_werkstatt", "industrie/giesserei", "industrie/chemiewerk"],
		["hinterhoefe/werkhof", "hinterhoefe/hinterhaus"],
	],
}
## Mögliche Betriebe je Gebiet (doppelt = häufiger).
const AREA_TYPES: Dictionary = {
	"INDUSTRIE": ["werk", "werk", "spedition", "kuehlhaus", "schrottplatz", "tanklager"],
	"INDUSTRIE_OST": ["werk", "tanklager", "tanklager", "schrottplatz", "spedition"],
	"VELAHAFEN": ["terminal", "terminal", "spedition", "kuehlhaus"],
}


## true, wenn Blöcke in [area_name] eingezäunte Betriebe sind.
static func is_industry(area_name: String) -> bool:
	return AREA_TYPES.has(area_name)


## Betrieb des Blocks mit Mitte [c] in [area_name] ("" außerhalb der Industrie).
static func business(area_name: String, c: Vector2) -> String:
	if not is_industry(area_name):
		return ""
	var types: Array = AREA_TYPES[area_name]
	var h := hash(Vector2i(roundi(c.x / 10.0), roundi(c.y / 10.0)))
	return types[absi(h) % types.size()]


## Modelle für die Kante von Block [b].
static func edge(b: BlockFinder.Block) -> Array:
	var kind := business(b.area_name, _centroid(b.polygon))
	if kind == "":
		return CityModelLists.AREA_MODELS[b.area_name]
	return BUSINESSES[kind][0]


## Modelle für Innenring [ring] von Block [b].
static func inner(ring: BlockFinder.Block, b: BlockFinder.Block) -> Array:
	var kind := business(b.area_name, _centroid(b.polygon))
	if kind == "":
		return CityModelLists.INNER_MODELS.get(
			ring.area_name, CityModelLists.AREA_MODELS[ring.area_name]
		)
	return BUSINESSES[kind][1]


static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for v: Vector2 in poly:
		c += v
	return c / maxf(1.0, poly.size())
