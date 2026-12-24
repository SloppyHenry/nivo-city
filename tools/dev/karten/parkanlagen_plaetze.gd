extends SceneTree
## Checks the lots of the car parks ([ParkingModels]) on the default map: which houses give way,
## whether somebody lives or shops there, how near the next ones are, how far the lanes are from
## the roadway and how level the ground is. Further lots can be tried out without the map.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/parkanlagen_plaetze.gd [key,x,z,rot …]

const LANE := 3.8
const REACH := 14.0
const NEAR := 6.0
const DOOR_M := 3.0

var _houses: Array[GlbPlacement] = []
var _boxes: Array[Rect2] = []
var _cover: StreetCover
var _field: HeightField
var _homes: Dictionary = {}
var _lanes: Dictionary = {}
var _doors := PackedVector2Array()


func _process(_delta: float) -> bool:
	var path := MapSource.LEGACY_PLAN
	# The car parks themselves already drove away what stood in their place.
	_houses = CityBuildings.plan_all(path, false)
	var sites: Array[Dictionary] = []
	for e: Dictionary in MapSource.placed_buildings(path):
		var p := BuildingOverrides.to_placement(e, BuildingAssets.rect(e["key"]))
		if ParkingModels.is_site(p):
			sites.append(e)
		else:
			_houses.append(p)
	_houses = _houses.filter(func(h: GlbPlacement) -> bool: return h.footprint.size() >= 3)
	for h: GlbPlacement in _houses:
		_boxes.append(GlbPlacement.bounds(h.footprint))
	_cover = PlanBasis.of(path).cover()
	_field = TerrainCodec.decode(MapSource.map_for(path).terrain)
	_homes = JSON.parse_string(
		FileAccess.get_file_as_string("res://resources/interiors/einheiten.json")
	)
	for s: Dictionary in ShopMap.of(_houses).sites:
		_doors.append(Vector2(float(s["px"]), float(s["pz"])))
	for arg: String in OS.get_cmdline_user_args().slice(1):
		var f := arg.split(",")
		var key := "%s/%s" % [ParkingModels.GROUP, f[0]]
		sites.append({"key": key, "x": float(f[1]), "z": float(f[2]), "rot": float(f[3])})
	for e: Dictionary in sites:
		_check(str(e["key"]), e)
	quit()
	return true


func _check(key: String, entry: Dictionary) -> void:
	var p := BuildingOverrides.to_placement(entry, BuildingAssets.rect(key))
	var road := _cover.on_road_at_all(p.footprint)
	print(
		"PLATZ ", JSON.stringify(entry), " Fahrbahn=", road, " Gehweg=", _cover.blocks(p.footprint)
	)
	print("  Umriss ", p.footprint)
	for i: int in _houses.size():
		var gap := _gap(p.footprint, _houses[i].footprint)
		if GlbPlacement.overlaps_one(p.footprint, _houses[i].footprint):
			print("  weicht ", _about(i))
		elif gap < NEAR:
			print("  nah %.1f m " % gap, _about(i))
	print("  Wege zur Fahrbahn ", _ways(key, p))
	var low := INF
	var top := -INF
	for c: Vector2 in p.footprint:
		var h := _field.height_at(c.x, c.y)
		low = minf(low, h)
		top = maxf(top, h)
	print("  Boden %.2f bis %.2f m" % [low, top])


## Model, middle, outline and what is in house [param i].
func _about(i: int) -> String:
	var h := _houses[i]
	var name := h.group + "/" + h.model
	var mid := BuildingOverrides.centroid_of(h.footprint)
	var door: Dictionary = ShopMap.entrance(h)
	var shop := false
	if not door.is_empty():
		var at: Vector3 = door["pos"]
		for d: Vector2 in _doors:
			shop = shop or d.distance_to(Vector2(at.x, at.z)) < DOOR_M
	var facts := [name, mid.x, mid.y, h.area_name, _homes.has(name), shop, h.footprint]
	return "%s %.1f/%.1f %s Spielerwohnung=%s Laden=%s %s" % facts


## How far (m) the roadway is from the front in each lane, INF if there is none or a house.
func _ways(key: String, p: GlbPlacement) -> Array[float]:
	if _lanes.is_empty():
		var file := "res://native/rust/src/parking/parking_sites.json"
		_lanes = JSON.parse_string(FileAccess.get_file_as_string(file))
	var front := BuildingAssets.rect(key).position.y
	var middles: Array = _lanes[key]["anlage"]["schranken"].map(
		func(b: Dictionary) -> float: return b["at"][0]
	)
	if middles.is_empty():  # the charging park has lanes without barriers
		middles = [14.0, -13.9]
	var out: Array[float] = []
	for x: float in middles:
		out.append(_way(p, x, front))
	return out


func _way(p: GlbPlacement, x: float, front: float) -> float:
	var d := 0.0
	while d < REACH:
		var strip := Rect2(x - LANE * 0.5, front - d - 0.25, LANE, 0.25)
		var foot := BuildingOverrides.footprint_of(p.transform, strip)
		var box := GlbPlacement.bounds(foot)
		for i: int in _houses.size():
			if _boxes[i].intersects(box) and GlbPlacement.overlaps_one(foot, _houses[i].footprint):
				return INF
		if _cover.on_road_at_all(foot):
			return d
		d += 0.25
	return INF


static func _gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var best := INF
	for i: int in a.size():
		for j: int in b.size():
			var pts := Geometry2D.get_closest_points_between_segments(
				a[i], a[(i + 1) % a.size()], b[j], b[(j + 1) % b.size()]
			)
			best = minf(best, pts[0].distance_to(pts[1]))
	return best
