class_name IndustryBusinesses
extends RefCounted
## Industry with logic: every block in an industrial area is a
## business (container terminal, tank farm, freight forwarder, cold store, scrapyard,
## plant) and only gets that business's models instead of a colorful mix. Which
## business depends fixedly on the block center. Outside industry,
## [constant CityModelLists.AREA_MODELS] and [constant CityModelLists.INNER_MODELS] apply.

## Business -> [models at the block edge, models in the block interior].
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
## Possible businesses per area (duplicated = more frequent).
const AREA_TYPES: Dictionary = {
	"INDUSTRIE": ["werk", "werk", "spedition", "kuehlhaus", "schrottplatz", "tanklager"],
	"INDUSTRIE_OST": ["werk", "tanklager", "tanklager", "schrottplatz", "spedition"],
	"VELAHAFEN": ["terminal", "terminal", "spedition", "kuehlhaus"],
}


## true if blocks in [area_name] are fenced businesses.
static func is_industry(area_name: String) -> bool:
	return AREA_TYPES.has(area_name)


## Whether [param key] belongs to one of the businesses.
static func has_model(key: String) -> bool:
	for lists: Array in BUSINESSES.values():
		if lists[0].has(key) or lists[1].has(key):
			return true
	return false


## Business of the block centered at [c] in [area_name] ("" outside industry).
static func business(area_name: String, c: Vector2) -> String:
	if not is_industry(area_name):
		return ""
	var types: Array = AREA_TYPES[area_name]
	var h := hash(Vector2i(roundi(c.x / 10.0), roundi(c.y / 10.0)))
	return types[absi(h) % types.size()]


## Models for the edge of block [b].
static func edge(b: BlockFinder.Block) -> Array:
	var kind := business(b.area_name, _centroid(b.polygon))
	if kind == "":
		return CityModelLists.AREA_MODELS[b.area_name]
	return BUSINESSES[kind][0]


## Models for inner ring [ring] of block [b].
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
