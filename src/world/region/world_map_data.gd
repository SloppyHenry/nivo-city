class_name WorldMapData
extends RefCounted
## Lädt `world_map.json` in typisierte Container von [class_name WorldMapTypes].
##
## Rein: keine Nodes, keine Seiteneffekt-Aufrufe. Die Daten werden nie verändert;
## neue Karten-Objekte entstehen erst hier (Loader), nicht durch Nachbearbeitung.

const MAP_PATH: String = "res://resources/world/world_map.json"

var rivers: Array[WorldMapTypes.River] = []
var lakes: Array[WorldMapTypes.Lake] = []
var districts: Array[WorldMapTypes.District] = []
var settlements: Array[WorldMapTypes.Settlement] = []
var pois: Array[WorldMapTypes.Poi] = []
var roads: Array[WorldMapTypes.RoadLine] = []
var land_use: Array[WorldMapTypes.LandUseZone] = []
var exclusion: WorldMapTypes.ExclusionZone = null
var waterfall: WorldMapTypes.Waterfall = null
var flat_rect: Rect2 = Rect2(-452.0, -452.0, 904.0, 904.0)
var flat_height: float = 212.0
var extent_min: float = -5000.0
var extent_max: float = 5000.0


## Lädt die Karte; bei Fehler: push_error und null statt Absturz.
static func load_file(path: String = MAP_PATH) -> WorldMapData:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Weltkarte nicht lesbar: %s." % path)
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is not Dictionary:
		push_error("Weltkarte ist kein JSON: %s." % path)
		return null
	var data := WorldMapData.new()
	data._fill(parsed)
	return data


## [x] und [z] liegen im flachen Raster-Gebiet der Stadt (flat_grid).
func is_inside_flat(x: float, z: float) -> bool:
	return flat_rect.has_point(Vector2(x, z))


## Wasserpegel an (x, z) in m über Meer; -1e9, wenn dort kein Gewässer ist.
## Flüsse: nächste Stelle der Mittellinie innerhalb der halben Breite (Pegel linear).
static func water_level_at(data: WorldMapData, x: float, z: float) -> float:
	var best := -1e9
	var point := Vector2(x, z)
	for river: WorldMapTypes.River in data.rivers:
		for i: int in range(river.points.size() - 1):
			var a := river.points[i]
			var b := river.points[i + 1]
			var closest := Geometry2D.get_closest_point_to_segment(
				point, Vector2(a.x, a.z), Vector2(b.x, b.z)
			)
			if closest.distance_to(point) > river.width * 0.5:
				continue
			var seg := Vector2(b.x - a.x, b.z - a.z)
			var t := 0.0
			if seg.length_squared() > 0.001:
				t = clampf((closest - Vector2(a.x, a.z)).dot(seg) / seg.length_squared(), 0.0, 1.0)
			best = maxf(best, lerpf(a.y, b.y, t))
	for lake: WorldMapTypes.Lake in data.lakes:
		if Geometry2D.is_point_in_polygon(point, lake.polygon):
			best = maxf(best, lake.level)
	return best


## Füllt alle Felder aus dem parsed-Dictionary.
func _fill(source: Dictionary) -> void:
	var extent: Dictionary = source.get("extent", {})
	extent_min = _num(extent.get("min"), -5000.0)
	extent_max = _num(extent.get("max"), 5000.0)
	var flat: Dictionary = source.get("flat_grid", {})
	var flat_raw: Array = flat.get("rect", [])
	if flat_raw.size() == 4:
		flat_rect = Rect2(
			_num(flat_raw[0], 0.0),
			_num(flat_raw[1], 0.0),
			_num(flat_raw[2], 0.0),
			_num(flat_raw[3], 0.0)
		)
	flat_height = _num(flat.get("height"), 212.0)
	for entry: Dictionary in source.get("rivers", []):
		rivers.append(_river_from(entry))
	for entry: Dictionary in source.get("lakes", []):
		lakes.append(_lake_from(entry))
	for entry: Dictionary in source.get("districts", []):
		districts.append(_district_from(entry))
	for entry: Dictionary in source.get("settlements", []):
		settlements.append(_settlement_from(entry))
	for entry: Dictionary in source.get("pois", []):
		pois.append(_poi_from(entry))
	for entry: Dictionary in source.get("roads", []):
		roads.append(_road_from(entry))
	for entry: Dictionary in source.get("land_use", []):
		land_use.append(_land_use_from(entry))
	var zone: Dictionary = source.get("exclusion_zone", {})
	var zone_center: Array = zone.get("center", [])
	if zone_center.size() == 2:
		exclusion = WorldMapTypes.ExclusionZone.new()
		exclusion.center = Vector2(_num(zone_center[0], 0.0), _num(zone_center[1], 0.0))
		exclusion.radius = _num(zone.get("radius"), 0.0)
	waterfall = _waterfall_from(source.get("waterfall", {}))


## Der Schleierfall aus dem waterfall-Block; null wenn pos fehlt.
func _waterfall_from(entry: Dictionary) -> WorldMapTypes.Waterfall:
	var fall_pos: Array = entry.get("pos", [])
	if fall_pos.size() != 2:
		return null
	var fall := WorldMapTypes.Waterfall.new()
	fall.name = _text(entry.get("name"))
	fall.pos = Vector2(_num(fall_pos[0], 0.0), _num(fall_pos[1], 0.0))
	fall.top = _num(entry.get("top"), 0.0)
	fall.bottom = _num(entry.get("bottom"), 0.0)
	return fall


## Ein Gewässersband: Punkte als Vector3(x, water_level, z).
func _river_from(entry: Dictionary) -> WorldMapTypes.River:
	var river := WorldMapTypes.River.new()
	river.id = _text(entry.get("id"))
	river.width = _num(entry.get("width"), 0.0)
	river.points = _height_points(entry.get("points", []))
	return river


## Ein See: level ist der flache Wasserpegel, das Polygon liegt bei (x, z).
func _lake_from(entry: Dictionary) -> WorldMapTypes.Lake:
	var lake := WorldMapTypes.Lake.new()
	lake.name = _text(entry.get("name"))
	lake.level = _num(entry.get("level"), 0.0)
	lake.toxic = _bool(entry.get("toxic"), false)
	lake.polygon = _polygon(entry.get("polygon", []))
	return lake


## Ein Stadtbezirk mit center und Polygon.
func _district_from(entry: Dictionary) -> WorldMapTypes.District:
	var district := WorldMapTypes.District.new()
	district.city = _text(entry.get("city"))
	district.kind = _text(entry.get("kind"))
	district.name = _text(entry.get("name"))
	district.inner = _bool(entry.get("inner"), false)
	district.height = _num(entry.get("height"), 0.0)
	var center: Array = entry.get("center", [])
	if center.size() == 2:
		district.center = Vector2(_num(center[0], 0.0), _num(center[1], 0.0))
	district.polygon = _polygon(entry.get("polygon", []))
	return district


## Ein Dorf: pos (x, z), height in Metern über Meer.
func _settlement_from(entry: Dictionary) -> WorldMapTypes.Settlement:
	var village := WorldMapTypes.Settlement.new()
	village.name = _text(entry.get("name"))
	village.height = _num(entry.get("height"), 0.0)
	village.abandoned = _bool(entry.get("abandoned"), false)
	var pos: Array = entry.get("pos", [])
	if pos.size() == 2:
		village.pos = Vector2(_num(pos[0], 0.0), _num(pos[1], 0.0))
	return village


## Ein besonderer Punkt der Karte mit Typ und Höhe.
func _poi_from(entry: Dictionary) -> WorldMapTypes.Poi:
	var poi := WorldMapTypes.Poi.new()
	poi.type = _text(entry.get("type"))
	poi.name = _text(entry.get("name"))
	poi.height = _num(entry.get("height"), 0.0)
	var pos: Array = entry.get("pos", [])
	if pos.size() == 2:
		poi.pos = Vector2(_num(pos[0], 0.0), _num(pos[1], 0.0))
	return poi


## Eine Straßen-Linie; Punkte als Vector3(x, terrain_height, z).
func _road_from(entry: Dictionary) -> WorldMapTypes.RoadLine:
	var line := WorldMapTypes.RoadLine.new()
	line.kind = _text(entry.get("kind"))
	line.name = _text(entry.get("name"))
	line.points = _height_points(entry.get("points", []))
	return line


## Eine Landnutzungsfläche; stripe_angle ist bei Wald und Ödland null.
func _land_use_from(entry: Dictionary) -> WorldMapTypes.LandUseZone:
	var zone := WorldMapTypes.LandUseZone.new()
	zone.kind = _text(entry.get("kind"))
	zone.name = _text(entry.get("name"))
	zone.stripe_angle = _num(entry.get("stripe_angle"), 0.0)
	zone.polygon = _polygon(entry.get("polygon", []))
	return zone


## Die Polygonpunkte [x, z] werden ein PackedVector2Array.
func _polygon(raw: Array) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for pair: Array in raw:
		polygon.append(Vector2(_num(pair[0], 0.0), _num(pair[1], 0.0)))
	return polygon


## Die Punkte [x, z, höhe] werden Vector3(x, höhe, z) – Höhe nach oben, z nach unten.
func _height_points(raw: Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	for triple: Array in raw:
		points.append(Vector3(_num(triple[0], 0.0), _num(triple[2], 0.0), _num(triple[1], 0.0)))
	return points


## JSON-Zahl; fehlt der Wert oder ist er null, greift [fallback].
func _num(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return float(value)
	return fallback


## JSON-Text; fehlt der Wert oder ist er null, bleibt der Name leer.
func _text(value: Variant) -> StringName:
	if value == null:
		return &""
	return StringName(str(value))


## JSON-Flag; fehlt der Wert oder ist er null, greift [fallback].
func _bool(value: Variant, fallback: bool) -> bool:
	if value is bool:
		return bool(value)
	return fallback
