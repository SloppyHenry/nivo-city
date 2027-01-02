class_name MobilNet
extends RefCounted
## The road network for navigation and charging stations, computed in Rust (`MobilNative`,
## docs/concepts/PHASE4_MOBIL.md). Server and game build it from the same [StreetGraph], so both
## know the same stations. Without the library there are neither stations nor routes.

const NATIVE := &"MobilNative"

## Areas a car put down beside the kerb keeps off besides the houses ([ParkedSpotFilter]).
var kept_free: Array[PackedVector2Array] = []
var _native: RefCounted = null
var _stations: Array = []
var _stands: Array = []
var _plan_text := ""


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Network of [param graph] with the footprints of [param buildings] for the 3D map; null
## without the library or graph.
## [param plan]: the map's street plan; its streets outside the graph (residential streets,
## paths) appear on the map, not in routing.
## [param objects]: what somebody placed on the map ([method map_objects]).
static func of(
	graph: StreetGraph,
	buildings: Array[GlbPlacement] = [],
	plan: StreetPlanData = null,
	objects: Array = []
) -> MobilNet:
	if graph == null or not available():
		return null
	var out := MobilNet.new()
	out._native = ClassDB.instantiate(NATIVE)
	out._native.call(&"set_net", export(graph, buildings, plan, objects))
	var data: Variant = JSON.parse_string(str(out._native.call(&"stations")))
	out._stations = data if data is Array else []
	var stands: Variant = JSON.parse_string(str(out._native.call(&"taxi_stands")))
	out._stands = stands if stands is Array else []
	return out


## Is the height of building model [param key] in the built-in table?
static func known_height(key: String) -> bool:
	return not available() or bool(ClassDB.class_call_static(NATIVE, &"known_height", key))


## `{knoten, kanten, wege, gebaeude}` as `MobilNative.set_net` reads it.
static func export(
	graph: StreetGraph,
	buildings: Array[GlbPlacement] = [],
	plan: StreetPlanData = null,
	objects: Array = []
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
		if b.footprint.size() < 3 or YardModels.has(YardModels.key_of(b)):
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
	var out := {"knoten": nodes, "kanten": edges, "wege": paths, "gebaeude": houses}
	out["haltepunkte"] = graph.stops
	out["ladesaeulen"] = _posts(buildings, objects)
	return JSON.stringify(out)


## The single objects of the active map ({key, x, z, rot}).
static func map_objects() -> Array:
	var green: Variant = MapSource.greenery(MapSource.LEGACY_PLAN)
	return (green as Dictionary)["objects"] if green is Dictionary else []


## Charging posts and charging parks [{modell, x, z, yaw}] among houses and objects of the map.
static func _posts(buildings: Array[GlbPlacement], objects: Array) -> Array:
	var out: Array = []
	for b: GlbPlacement in buildings:
		var key := "%s/%s" % [b.group, b.model]
		if _has_posts(key):
			var at := b.transform.origin
			var yaw := b.transform.basis.get_euler().y
			out.append({"modell": key, "x": at.x, "z": at.z, "yaw": yaw})
	for o: Dictionary in objects:
		if _has_posts(str(o["key"])):
			var yaw := deg_to_rad(float(o.get("rot", 0.0)))
			out.append({"modell": o["key"], "x": float(o["x"]), "z": float(o["z"]), "yaw": yaw})
	return out


static func _has_posts(key: String) -> bool:
	return available() and bool(ClassDB.class_call_static(NATIVE, &"has_posts", key))


## [{id, name, x, z, yaw, gesetzt}].
func stations() -> Array:
	return _stations


## The station with [param id]; {} if there is none.
func station(id: String) -> Dictionary:
	for s: Variant in _stations:
		if s is Dictionary and str(s.get("id", "")) == id:
			return s
	return {}


## Taxi stands [{id, name, x, z, yaw, plaetze: [{x, z, yaw}]}].
func taxi_stands() -> Array:
	return _stands


## Can a taxi be hailed at [param at] (close enough to a road)?
func taxi_kerb(at: Vector2) -> bool:
	return bool(_native.call(&"taxi_kerb", at.x, at.y))


## The paid taxi ride {punkte, spuren, rand, meter} on the roadway; {} without one.
func taxi_way(from: Vector2, to: Vector2) -> Dictionary:
	return _route_of(str(_native.call(&"taxi_way", from.x, from.y, to.x, to.y)))


## Way {punkte, spuren, rand, meter} of a taxi hailed at [param at]; {} without one.
func taxi_approach(at: Vector2) -> Dictionary:
	return _route_of(str(_native.call(&"taxi_approach", at.x, at.y)))


## Way {punkte, spuren, rand, meter} of a taxi driving off from [param at] facing [param yaw]; {} without one.
func taxi_leave(at: Vector2, yaw: float) -> Dictionary:
	return _route_of(str(_native.call(&"taxi_leave", at.x, at.y, yaw)))


## Fare in CR for [param meter] at [param base] CR plus one per started [param per_cr] m.
static func fare(meter: int, base: int, per_cr: int) -> int:
	if not available():
		return base + ceili(maxf(meter, 0) / maxf(per_cr, 1))
	return int(ClassDB.class_call_static(NATIVE, &"taxi_fare", meter, base, per_cr))


## Metres a player may move in taxi mode for a paid ride of [param meter].
static func taxi_allowance(meter: int) -> float:
	if not available():
		return 0.0
	return float(ClassDB.class_call_static(NATIVE, &"taxi_allowance", meter))


## The built-in tariff (base fare, metres per CR).
static func default_tariff() -> Vector2i:
	if not available():
		return Vector2i(5, 250)
	var t: PackedInt64Array = ClassDB.class_call_static(NATIVE, &"taxi_default_tariff")
	return Vector2i(t[0], t[1])


static func _route_of(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return data if data is Dictionary else {}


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


## Kerbside spots occupied at hour [param hour] (0..24) and [param density] (percent,
## [ParkingSetting]) [{x, z, yaw, k, r, art}] (Rust `parken.rs`); the same on every machine.
func parked_cars(hour: float, seed: int, density: float) -> Array:
	var raw: Variant = _native.call(&"parked_cars", hour, seed, density)
	var data: Variant = JSON.parse_string(str(raw))
	return data if data is Array else []


## Every kerbside spot, occupied or not, as in [method parked_cars].
func kerb_spots(seed: int) -> Array:
	var data: Variant = JSON.parse_string(str(_native.call(&"kerb_spots", seed)))
	return data if data is Array else []


## Points no parked car may cover ([ParkedSpotFilter]); drops the cached spots.
func set_kerb_blocked(points: PackedVector2Array) -> void:
	_native.call(&"set_kerb_blocked", points)


## The kerb spot that stays free at [param density] nearest [param at] within
## [param range_m] where none of the cars [param taken] stands: Vector3(x, z, yaw), or
## Vector3.INF if there is none.
func free_kerb_spot(
	at: Vector2, range_m: float, seed: int, density: float, taken := PackedVector2Array()
) -> Vector3:
	var p: PackedFloat64Array = _native.call(
		&"free_kerb_spot", at.x, at.y, range_m, seed, density, taken
	)
	return Vector3(p[0], p[1], p[2]) if p.size() == 3 else Vector3.INF
