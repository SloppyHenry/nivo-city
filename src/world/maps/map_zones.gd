class_name MapZones
extends RefCounted
## Zones of a map ([member MapData.zones], key `zonen`): areas with a kind, a building style,
## a storey range, a density and a district name. "Viertel füllen" follows them
## ([method fill_rules]); the game reads district names through [method district_at].
## Zones add to the painted districts (`viertel`); without a zone everything stays as before.

## Kinds in display order.
const KINDS: Array[String] = ["wohnen", "gewerbe", "industrie", "park", "altstadt", "hafen", "frei"]
const LABELS := {
	"wohnen": "Wohnen",
	"gewerbe": "Gewerbe",
	"industrie": "Industrie",
	"park": "Park",
	"altstadt": "Altstadt",
	"hafen": "Hafen",
	"frei": "frei",
}
## Building style (catalog district) of a kind when the zone names none.
const DEFAULT_STYLE := {
	"wohnen": "WOHNBLOCKS",
	"gewerbe": "BAHNHOFSVIERTEL",
	"industrie": "INDUSTRIE",
	"altstadt": "ALTSTADT",
	"hafen": "VELAHAFEN",
}
## Storey limits a zone may carry, and the metres of one storey (model height → storeys).
const MAX_FLOORS := 60
const FLOOR_M := 3.0
## At most this many zones and points per zone.
const MAX_ZONES := 2000
const MAX_POINTS := 2000


## A new zone of [param kind] over [param pts] (all values JSON-safe).
static func make(kind: String, pts: PackedVector2Array, name: String = "") -> Dictionary:
	return {
		"art": kind,
		"name": name,
		"stil": "",
		"geschosse": [0.0, float(MAX_FLOORS)],
		"dichte": 1.0,
		"punkte": points_out(pts),
	}


## Polygon of [param zone].
static func polygon(zone: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var pts: Variant = zone.get("punkte", [])
	for p: Variant in pts if pts is Array else []:
		if p is Array and (p as Array).size() >= 2:
			out.append(Vector2(float(p[0]), float(p[1])))
	return out


## JSON list [[x, z] ...] of [param pts], rounded to centimetres.
static func points_out(pts: PackedVector2Array) -> Array:
	var out: Array = []
	for p: Vector2 in pts:
		out.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
	return out


## Index of the zone at [param p] (the last drawn lies on top), -1 if none.
static func index_at(map: MapData, p: Vector2) -> int:
	if map == null:
		return -1
	for i: int in range(map.zones.size() - 1, -1, -1):
		var poly := polygon(map.zones[i])
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(p, poly):
			return i
	return -1


## The zone at [param p]; empty if none.
static func zone_at(map: MapData, p: Vector2) -> Dictionary:
	var i := index_at(map, p)
	return map.zones[i] if i >= 0 else {}


## District name at [param p] for the game map: the zone's name, "" outside named zones.
static func district_at(map: MapData, p: Vector2) -> String:
	return str(zone_at(map, p).get("name", ""))


## All district names with their zone centres: [{name, x, z}], for map labels in the game.
static func districts(map: MapData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z: Dictionary in map.zones if map != null else []:
		var name := str(z.get("name", ""))
		var poly := polygon(z)
		if name.is_empty() or poly.size() < 3:
			continue
		var c := centre(poly)
		out.append({"name": name, "x": c.x, "z": c.y})
	return out


static func centre(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for v: Vector2 in poly:
		c += v
	return c / maxf(1.0, float(poly.size()))


## How "Viertel füllen" fills inside [param zone]: {style, min, max, density, empty}.
## `style` "" = as without zone; `empty` = no houses at all (park).
static func fill_rules(zone: Dictionary) -> Dictionary:
	var kind := str(zone.get("art", "frei"))
	var style := str(zone.get("stil", ""))
	if style.is_empty():
		style = str(DEFAULT_STYLE.get(kind, ""))
	var floors: Variant = zone.get("geschosse", [])
	var lo := 0
	var hi := MAX_FLOORS
	if floors is Array and (floors as Array).size() >= 2:
		lo = clampi(int(floors[0]), 0, MAX_FLOORS)
		hi = clampi(int(floors[1]), lo, MAX_FLOORS)
	var density := clampf(float(zone.get("dichte", 1.0)), 0.0, 1.0)
	return {"style": style, "min": lo, "max": hi, "density": density, "empty": kind == "park"}


## Storeys of a model of height [param h] metres (at least one).
static func floors_of(h: float) -> int:
	return maxi(1, roundi(h / FLOOR_M))


## [param keys] whose storeys lie in [lo, hi] by [param heights] (key → metres); may be empty.
static func keys_in_floors(
	keys: Array[String], heights: Dictionary, lo: int, hi: int
) -> Array[String]:
	var out: Array[String] = []
	for k: String in keys:
		var f := floors_of(float(heights.get(k, FLOOR_M)))
		if f >= lo and f <= hi:
			out.append(k)
	return out
