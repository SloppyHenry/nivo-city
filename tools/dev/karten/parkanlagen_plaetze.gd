extends SceneTree
## Lots for car parks ([ParkingModels]) on the default map. With entries it checks them: which
## houses would go, whether somebody lives or shops there, how near the next ones are and how far
## the lanes are from the street. Without entries it looks for lots where no house has to go,
## front to the street, both lanes at the roadway, nearest to the wanted place first.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/parkanlagen_plaetze.gd [key,x,z,rot …] [suche=key,x,z …]

const LANE := 3.8
const REACH := 14.0
const NEAR := 6.0
const STEP := 2.0
const BEST := 6
const APART := 30.0
## Distances of the front from the edge of the block (m).
const SETBACKS: Array[float] = [0.1, 1.5, 3.0, 5.0]
const DOOR_M := 3.0

var _houses: Array[GlbPlacement] = []
var _boxes: Array[Rect2] = []
var _cover: StreetCover
var _homes: Dictionary = {}
var _lanes: Dictionary = {}
var _doors := PackedVector2Array()


func _process(_delta: float) -> bool:
	var path := MapSource.LEGACY_PLAN
	_houses = CityBuildings.plan_all(path).filter(
		func(h: GlbPlacement) -> bool: return h.footprint.size() >= 3
	)
	for h: GlbPlacement in _houses:
		_boxes.append(GlbPlacement.bounds(h.footprint))
	_cover = PlanBasis.of(path).cover()
	_homes = JSON.parse_string(
		FileAccess.get_file_as_string("res://resources/interiors/einheiten.json")
	)
	for s: Dictionary in ShopMap.of(_houses).sites:
		_doors.append(Vector2(float(s["px"]), float(s["pz"])))
	for arg: String in OS.get_cmdline_user_args().slice(1):
		var f := arg.trim_prefix("suche=").split(",")
		var key := "%s/%s" % [ParkingModels.GROUP, f[0]]
		if arg.begins_with("suche="):
			_search(key, Vector2(float(f[1]), float(f[2])), PlanBasis.of(path).blocks())
		else:
			_check(key, {"x": float(f[1]), "z": float(f[2]), "rot": float(f[3])})
	quit()
	return true


func _check(key: String, entry: Dictionary) -> void:
	entry["key"] = key
	var p := BuildingOverrides.to_placement(entry, BuildingAssets.rect(key))
	print("PLATZ ", JSON.stringify(entry), " Fahrbahn=", _cover.on_road_at_all(p.footprint))
	print("  Umriss ", p.footprint)
	for i: int in _houses.size():
		var gap := _gap(p.footprint, _houses[i].footprint)
		if GlbPlacement.overlaps_one(p.footprint, _houses[i].footprint):
			print("  weicht ", _about(i))
		elif gap < NEAR:
			print("  nah %.1f m " % gap, _about(i))
	print("  Wege zur Fahrbahn ", _ways(key, p))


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


func _search(key: String, wish: Vector2, blocks: Array[BlockFinder.Block]) -> void:
	var found: Array[Dictionary] = []
	for b: BlockFinder.Block in blocks:
		if b.outer or not b.island.is_empty():
			continue
		var area := b.clear if not b.clear.is_empty() else b.polygon
		var box := GlbPlacement.bounds(b.polygon)
		var near: Array[int] = []
		for i: int in _houses.size():
			if _boxes[i].intersects(box):
				near.append(i)
		for i: int in b.polygon.size():
			var ends := [b.polygon[i], b.polygon[(i + 1) % b.polygon.size()]]
			_edge(key, b, area, ends, near, found)
	for f: Dictionary in found:
		f["weit"] = snappedf(wish.distance_to(Vector2(f["x"], f["z"])), 1.0)
	found.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["weit"] < q["weit"])
	print("SUCHE %s: %d Lagen ohne Abriss" % [key, found.size()])
	var shown: Array[Vector2] = []
	for f: Dictionary in found:
		var at := Vector2(f["x"], f["z"])
		if shown.any(func(o: Vector2) -> bool: return o.distance_to(at) < APART):
			continue
		shown.append(at)
		print("  FREI ", JSON.stringify(f))
		if shown.size() >= BEST:
			break


func _edge(
	key: String,
	b: BlockFinder.Block,
	area: PackedVector2Array,
	ends: Array,
	near: Array[int],
	found: Array[Dictionary]
) -> void:
	var lot := BuildingAssets.rect(key)
	var from: Vector2 = ends[0]
	var to: Vector2 = ends[1]
	var length := from.distance_to(to)
	if length < lot.size.x * 0.6:
		return
	var out := (to - from).normalized().orthogonal()
	if Geometry2D.is_point_in_polygon((from + to) * 0.5 + out * 0.5, b.polygon):
		out = -out
	var rot := atan2(-out.x, -out.y)
	var right := Vector2(cos(rot), -sin(rot))
	for back: float in SETBACKS:
		var s := 0.0
		while s <= length:
			var o := from.lerp(to, s / length) + out * (lot.position.y - back)
			o -= right * lot.get_center().x
			s += STEP
			var entry := {"key": key, "x": snappedf(o.x, 0.01), "z": snappedf(o.y, 0.01)}
			entry["rot"] = snappedf(rad_to_deg(rot), 0.01)
			var p := BuildingOverrides.to_placement(entry, lot)
			if not _is_free(p, area, near):
				continue
			var ways := _ways(key, p)
			if ways.has(INF):
				continue
			entry["wege"] = ways
			entry["gebiet"] = b.area_name
			found.append(entry)


func _is_free(p: GlbPlacement, area: PackedVector2Array, near: Array[int]) -> bool:
	for c: Vector2 in p.footprint:
		if not Geometry2D.is_point_in_polygon(c, area):
			return false
	if not Geometry2D.clip_polygons(p.footprint, area).is_empty():
		return false
	for i: int in near:
		if GlbPlacement.overlaps_one(p.footprint, _houses[i].footprint):
			return false
	return not _cover.blocks(p.footprint)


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
