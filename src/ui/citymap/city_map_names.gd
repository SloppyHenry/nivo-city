class_name CityMapNames
extends RefCounted
## Names and marks that come from the map itself: districts, squares, landmarks, rivers, the
## subway and the special places of [MapPlaces].

## How important a name is: large ones show on the whole city, squares only close up.
enum Rank { DISTRICT, LANDMARK, SQUARE, WATER }

## Written names of the districts of the bundled city (stored in capitals without umlauts).
const DISTRICTS := {
	"TÜRMEVIERTEL": "Türmeviertel",
	"INDUSTRIE_OST": "Industrie Ost",
	"BRUECKENVIERTEL": "Brückenviertel",
	"SUEDSTADT": "Südstadt",
}
## Houses everybody looks for: name in both languages and icon.
const LANDMARKS := {
	"koeln_kirchen/koelner_dom": ["Dom", "Cathedral", &"skyline"],
	"wahrzeichen/museum": ["Museum", "Museum", &"picture"],
	"wahrzeichen/konzerthaus": ["Konzerthaus", "Concert hall", &"speaker"],
	"wahrzeichen/bibliothek": ["Bibliothek", "Library", &"orders"],
	"wahrzeichen/oper": ["Oper", "Opera", &"speaker"],
	"wahrzeichen/rathaus": ["Rathaus", "City hall", &"flag"],
	"wahrzeichen/sternwarte": ["Sternwarte", "Observatory", &"sparkle"],
	"wachen/bld_klinik": ["Klinik", "Hospital", &"heart"],
	"wachen/bld_polizei": ["Polizei", "Police", &"alert"],
	"freizeit/xxl_kino": ["Kino Lumo", "Lumo cinema", &"video"],
	"freizeit/autokino": ["Autokino", "Drive-in cinema", &"video"],
	"freizeit/bowlingcenter": ["Bowling", "Bowling", &"sparkle"],
	"flughafen/xxl_terminal_main": ["Terminal", "Terminal", &"door"],
}
## Kind of pin per kind of special place; the others stay hidden.
const PLACES := {
	"liegeplatz": &"boot",
	"parkplatz": &"parken",
	"tankstelle": &"tanken",
	"aussicht": &"aussicht",
}


static func fill(
	out: CityMapData, plan: StreetPlanData, houses: Array[GlbPlacement], map: MapData
) -> void:
	for a: StreetPlanData.Area in plan.areas:
		_label(out, pretty(a.name), middle(CityMapShapes.outline(a), out), Rank.DISTRICT)
	for p: StreetPlanData.Plaza in plan.plazas:
		_label(out, p.name, Vector2(p.center.x, p.center.z), Rank.SQUARE)
	_landmarks(out, houses)
	for s: Dictionary in plan.stops:
		if str(s.get("art", "")) == "bus":
			out.add_spots(&"bus", [s])
	if WaterQuery.has_city_water():
		_rivers(out)
	if map == null:
		return
	for z: Dictionary in MapZones.districts(map):
		_label(out, str(z["name"]), Vector2(float(z["x"]), float(z["z"])), Rank.DISTRICT)
	for p: Dictionary in map.places:
		var kind: StringName = PLACES.get(str(p.get("art", "")), &"")
		if kind != &"":
			out.places.append(
				{"kind": kind, "name": str(p.get("name", "")), "at": MapPlaces.spot(p)}
			)
	_subway(out, map.metro)


## Stored district name as it is written: "INDUSTRIE_OST" → "Industrie Ost".
static func pretty(stored: String) -> String:
	if DISTRICTS.has(stored):
		return DISTRICTS[stored]
	return stored.replace("_", " ").capitalize() if stored == stored.to_upper() else stored


## A point well inside [param ring], where the streets are: the name stands on the district.
static func middle(ring: PackedVector2Array, data: CityMapData) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for s: PackedVector2Array in data.streets:
		for p: Vector2 in s:
			if Geometry2D.is_point_in_polygon(p, ring):
				sum += p
				n += 1
	if n > 2 and Geometry2D.is_point_in_polygon(sum / n, ring):
		return sum / n
	return MapZones.centre(ring)


static func _label(out: CityMapData, text: String, at: Vector2, rank: Rank) -> void:
	if not text.is_empty():
		out.labels.append({"name": text, "at": at, "rank": rank})


static func _landmarks(out: CityMapData, houses: Array[GlbPlacement]) -> void:
	for h: GlbPlacement in houses:
		var mark: Array = LANDMARKS.get(h.group + "/" + h.model, [])
		if not mark.is_empty():
			var at := Vector2(h.transform.origin.x, h.transform.origin.z)
			var text: String = mark[1] if MapWords.english() else mark[0]
			out.labels.append({"name": text, "at": at, "rank": Rank.LANDMARK, "icon": mark[2]})


## River names of the world map where the river passes the city.
static func _rivers(out: CityMapData) -> void:
	for r: Dictionary in WorldGround.load_map(WorldGround.MAP).get("rivers", []):
		var best := Vector2.INF
		for p: Array in r["points"]:
			var at := Vector2(float(p[0]), float(p[1]))
			var closer := at.distance_to(out.bounds.get_center())
			if out.bounds.grow(CityMapData.MARGIN).has_point(at) and WaterQuery.at(at).wet():
				if best == Vector2.INF or closer < best.distance_to(out.bounds.get_center()):
					best = at
		if best != Vector2.INF:
			_label(out, str(r.get("name", "")), best, Rank.WATER)


static func _subway(out: CityMapData, metro: Dictionary) -> void:
	var stations := {}
	for s: Dictionary in metro.get("bahnhoefe", []):
		stations[int(s["id"])] = s
	var line_of := {}
	for l: Dictionary in metro.get("linien", []):
		for id: Variant in l.get("halte", []):
			line_of[int(id)] = l
	for id: int in stations:
		var s: Dictionary = stations[id]
		var line: Dictionary = line_of.get(id, {})
		var title := "%s %s" % [str(line.get("name", "U")).get_slice(" ", 0), s.get("name", "")]
		out.add_spots(&"metro", [{"name": title.strip_edges(), "x": s["x"], "z": s["z"]}])
	for t: Dictionary in metro.get("strecken", []):
		var a: Dictionary = stations.get(int((t["a"] as Array)[0]), {})
		var b: Dictionary = stations.get(int((t["b"] as Array)[0]), {})
		if a.is_empty() or b.is_empty():
			continue
		var points := PackedVector2Array([Vector2(float(a["x"]), float(a["z"]))])
		points.append_array(Minimap.points(t.get("punkte", [])))
		points.append(Vector2(float(b["x"]), float(b["z"])))
		var line: Dictionary = line_of.get(int((t["a"] as Array)[0]), {})
		var color := Color.from_string(str(line.get("farbe", "")), NeonPalette.NEON_CYAN)
		out.metro.append({"line": points, "color": color.darkened(0.15)})
