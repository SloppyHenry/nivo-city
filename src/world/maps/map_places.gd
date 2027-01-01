class_name MapPlaces
extends RefCounted
## Special places of a map ([member MapData.places], key `orte`): point marks {art, name, x, z}
## (a boat berth `liegeplatz` also has the bow's direction `richtung` in degrees, [BoatBerths])
## and area marks {art, name, punkte [[x, z] ...], richtung}. Query API for the game:
## [method of_kind] and [method blocked_at]. Inside a no-go area (`sperrzone`) nothing is placed
## automatically (district filler, greenery) and no AI drives or walks.

const KINDS: Array[String] = [
	"mission", "laden", "parkplatz", "tankstelle", "sperrzone", "aussicht", "liegeplatz"
]
const LABELS := {
	"mission": "Missionspunkt",
	"laden": "Ladenpunkt",
	"parkplatz": "Parkplatz",
	"tankstelle": "Tankstelle",
	"sperrzone": "Sperrzone",
	"aussicht": "Aussichtspunkt",
	"liegeplatz": "Bootsliegeplatz",
}
## Kinds that are areas; the others are points.
const AREA_KINDS: Array[String] = ["parkplatz", "sperrzone"]
const BLOCKED := "sperrzone"
const BERTH := "liegeplatz"
const MAX_PLACES := 5000


static func is_area(kind: String) -> bool:
	return kind in AREA_KINDS


## A point mark.
static func point(kind: String, p: Vector2, name: String = "") -> Dictionary:
	return {"art": kind, "name": name, "x": snappedf(p.x, 0.01), "z": snappedf(p.y, 0.01)}


## An area mark; [param dir] is the parking direction in degrees (yaw, parking lots only).
static func area(
	kind: String, pts: PackedVector2Array, name: String = "", dir := 0.0
) -> Dictionary:
	var d := {"art": kind, "name": name, "punkte": MapZones.points_out(pts)}
	if kind == "parkplatz":
		d["richtung"] = snappedf(dir, 0.1)
	return d


## Every place of [param kind] on [param map] (copies).
static func of_kind(map: MapData, kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in map.places if map != null else []:
		if str(p.get("art", "")) == kind:
			out.append(p.duplicate(true))
	return out


## Position of a place: the point, or the centre of the area.
static func spot(place: Dictionary) -> Vector2:
	if place.has("punkte"):
		return MapZones.centre(MapZones.polygon(place))
	return Vector2(float(place.get("x", 0.0)), float(place.get("z", 0.0)))


## Polygons of all no-go areas of [param map].
static func blocked_areas(map: MapData) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for p: Dictionary in map.places if map != null else []:
		if str(p.get("art", "")) == BLOCKED:
			var poly := MapZones.polygon(p)
			if poly.size() >= 3:
				out.append(poly)
	return out


## Like [method blocked_areas] for the map behind [param plan_path].
static func blocked_on(plan_path: String) -> Array[PackedVector2Array]:
	return blocked_areas(MapSource.map_for(plan_path))


## [param list] without what the plan of [param plan_path] put into no-go areas.
static func keep_off(list: Array[GlbPlacement], plan_path: String) -> Array[GlbPlacement]:
	return out_of(list, blocked_on(plan_path))


## [param list] without what stands in one of [param areas].
static func out_of(
	list: Array[GlbPlacement], areas: Array[PackedVector2Array]
) -> Array[GlbPlacement]:
	if areas.is_empty():
		return list
	return list.filter(
		func(p: GlbPlacement) -> bool:
			return not in_any(areas, Vector2(p.transform.origin.x, p.transform.origin.z))
	)


## True if [param p] lies in a no-go area of [param map].
static func blocked_at(map: MapData, p: Vector2) -> bool:
	return in_any(blocked_areas(map), p)


static func in_any(polys: Array[PackedVector2Array], p: Vector2) -> bool:
	for poly: PackedVector2Array in polys:
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	return false


## Index of the place nearest to [param p] within [param reach] m (areas: inside counts), -1.
static func index_near(map: MapData, p: Vector2, reach: float) -> int:
	var best := -1
	var best_d := reach
	for i: int in map.places.size():
		var pl: Dictionary = map.places[i]
		if pl.has("punkte") and Geometry2D.is_point_in_polygon(p, MapZones.polygon(pl)):
			return i
		var d := spot(pl).distance_to(p)
		if d <= best_d:
			best = i
			best_d = d
	return best
