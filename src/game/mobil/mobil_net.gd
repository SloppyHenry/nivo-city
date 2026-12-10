class_name MobilNet
extends RefCounted
## The road network for navigation and charging stations, computed in Rust (`MobilNative`,
## docs/concepts/PHASE4_MOBIL.md). Server and game build it from the same [StreetGraph], so both
## know the same stations. Without the library there are neither stations nor routes.

const NATIVE := &"MobilNative"

var _native: RefCounted = null
var _stations: Array = []
var _plan_text := ""


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Network of [param graph] with the footprints of [param buildings] for the 3D map; null
## without the library or graph.
## [param plan]: the map's street plan; its streets outside the graph (residential streets,
## paths) appear on the map, not in routing.
static func of(
	graph: StreetGraph, buildings: Array[GlbPlacement] = [], plan: StreetPlanData = null
) -> MobilNet:
	if graph == null or not available():
		return null
	var out := MobilNet.new()
	out._native = ClassDB.instantiate(NATIVE)
	out._native.call(&"set_net", export(graph, buildings, plan))
	var data: Variant = JSON.parse_string(str(out._native.call(&"stations")))
	out._stations = data if data is Array else []
	return out


## Is the height of building model [param key] in the built-in table?
static func known_height(key: String) -> bool:
	return not available() or bool(ClassDB.class_call_static(NATIVE, &"known_height", key))


## `{knoten, kanten, wege, gebaeude}` as `MobilNative.set_net` reads it.
static func export(
	graph: StreetGraph, buildings: Array[GlbPlacement] = [], plan: StreetPlanData = null
) -> String:
	var nodes: Array = []
	for p: Vector3 in graph.nodes:
		nodes.append([snappedf(p.x, 0.1), snappedf(p.z, 0.1)])
	var edges: Array = []
	for e: StreetGraph.Edge in graph.edges:
		var points: Array = []
		for p: Vector3 in e.points:
			points.append([snappedf(p.x, 0.1), snappedf(p.z, 0.1)])
		(
			edges
			. append(
				{
					"a": e.a,
					"b": e.b,
					"klasse": e.cls,
					"breite": StreetGraph.ROAD_WIDTH[e.cls],
					"punkte": points,
				}
			)
		)
	var houses: Array = []
	for b: GlbPlacement in buildings:
		if b.footprint.size() < 3:
			continue
		var outline: Array = []
		for q: Vector2 in b.footprint:
			outline.append([snappedf(q.x, 0.1), snappedf(q.y, 0.1)])
		var scale := b.transform.basis.y.length()
		var key := "%s/%s" % [b.group, b.model]
		var house := {"modell": key, "skala": snappedf(scale, 0.01), "punkte": outline}
		# Models of the map that the built-in table lacks are measured (own maps).
		if not known_height(key):
			var height := ModelHeights.of(key)
			if not is_nan(height):
				house["hoehe"] = height
		houses.append(house)
	var paths: Array = []
	for road: StreetPlanData.Poly in [] if plan == null else plan.roads:
		if road.cls < 0 or StreetGraph.GRAPH_CLASSES.has(road.cls) or road.points.size() < 2:
			continue  # tracks, and streets the graph already has
		var points: Array = []
		for p: Vector3 in road.points:
			points.append([snappedf(p.x, 0.1), snappedf(p.z, 0.1)])
		paths.append({"klasse": road.cls, "punkte": points})
	return JSON.stringify({"knoten": nodes, "kanten": edges, "wege": paths, "gebaeude": houses})


## [{id, name, x, z, yaw}].
func stations() -> Array:
	return _stations


## The station with [param id]; {} if there is none.
func station(id: String) -> Dictionary:
	for s: Variant in _stations:
		if s is Dictionary and str(s.get("id", "")) == id:
			return s
	return {}


## {strassen, grenzen} for the phone (computed once).
func plan() -> Dictionary:
	if _plan_text.is_empty():
		_plan_text = str(_native.call(&"city_plan"))
	var data: Variant = JSON.parse_string(_plan_text)
	return data if data is Dictionary else {}


## {punkte, meter}; {} if there is no route.
func route(from: Vector2, to: Vector2) -> Dictionary:
	var text := str(_native.call(&"route", from.x, from.y, to.x, to.y))
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return data if data is Dictionary else {}


## Part [param part] of the buildings: {teil, teile, gebaeude}.
func buildings(part: int) -> Dictionary:
	var data: Variant = JSON.parse_string(str(_native.call(&"buildings", part)))
	return data if data is Dictionary else {}


## The next turn-by-turn step of route [param navi] ({punkte, schritte}) for position
## [param at]: {art, x, z, bei_m, in_m}, or {} if none is left.
static func next_step(navi: Dictionary, at: Vector2) -> Dictionary:
	if not available() or not navi.has("schritte"):
		return {}
	var raw := JSON.stringify({"punkte": navi.get("punkte", []), "schritte": navi["schritte"]})
	var text := str(ClassDB.class_call_static(NATIVE, &"next_step", raw, at.x, at.y))
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return data if data is Dictionary else {}


## [distance from the line, metres left, arrived 0/1, off the route 0/1] of [param at] on
## route points [param points].
static func on_route(points: Array, at: Vector2) -> PackedFloat64Array:
	if not available():
		return PackedFloat64Array([INF, 0.0, 0.0, 0.0])
	return ClassDB.class_call_static(NATIVE, &"on_route", JSON.stringify(points), at.x, at.y)
