extends SceneTree
## Looks for lots of the pubs, bars and clubs ([NightlifeModels]) on the default map: house
## and terrace inside a block, front to the street, nothing lost that somebody lives in,
## works in or shops at. Prints the best spots as entries for `gebaeude.gesetzt`.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/nachtleben_plaetze.gd [kneipe_ecke …]

const STEP := 1.0
const BEST := 6
## Free width beside the +x end of a corner pub up to the second street (m).
const CORNER_TOL := 4.0
## Free space in front of the house (m): no wall of another house right at the door.
const FRONT := 9.0
const AREAS_FOR: Dictionary = {
	"nachtleben/kneipe_altstadt": ["ALTSTADT"],
	"nachtleben/kneipe_ecke": ["ALTSTADT", "KULTURMEILE", "BAHNHOFSVIERTEL"],
	"nachtleben/brauhaus": ["ALTSTADT", "KULTURMEILE"],
	"nachtleben/irish_pub": ["ALTSTADT", "KULTURMEILE"],
	"nachtleben/livemusik": ["KULTURMEILE", "BAHNHOFSVIERTEL"],
	"nachtleben/rooftop_bar": ["KULTURMEILE", "TÜRMEVIERTEL"],
	"nachtleben/shisha_lounge": ["BAHNHOFSVIERTEL", "KULTURMEILE"],
	"nachtleben/billardkneipe": ["BAHNHOFSVIERTEL", "INDUSTRIE"],
	"nachtleben/grossraumdisco": ["BAHNHOFSVIERTEL", "INDUSTRIE"],
	"nachtleben/techno_club": ["INDUSTRIE", "INDUSTRIE_OST"],
}

var _houses: Array[GlbPlacement] = []
var _kept: Dictionary = {}


func _process(_delta: float) -> bool:
	var path := MapSource.LEGACY_PLAN
	_houses = CityBuildings.plan_all(path)
	_keep()
	var areas := {}
	for p: GlbPlacement in _houses:
		areas[p.area_name] = int(areas.get(p.area_name, 0)) + 1
	print("PLAETZE Haeuser=%d geschuetzt=%d %s" % [_houses.size(), _kept.size(), areas])
	var blocks := PlanBasis.of(path).blocks()
	var only := OS.get_cmdline_user_args().slice(1)
	for key: String in AREAS_FOR:
		if not only.is_empty() and not only.has(key.get_file()):
			continue
		var found: Array[Dictionary] = []
		for b: BlockFinder.Block in blocks:
			if not b.outer and b.island.is_empty() and b.area_name in AREAS_FOR[key]:
				_search(key, b, found)
		found.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["cost"] < q["cost"])
		print("PLATZ %s: %d" % [key, found.size()])
		for f: Dictionary in _spread(found):
			print("   ", JSON.stringify(f))
	quit()
	return true


## Buildings that must stay: homes, shops and vending machines, workplaces, landmarks.
func _keep() -> void:
	var homes: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://resources/interiors/einheiten.json")
	)
	var map := ShopMap.of(_houses)
	var doors := PackedVector2Array()
	for s: Dictionary in map.sites:
		doors.append(Vector2(float(s["px"]), float(s["pz"])))
	for i: int in _houses.size():
		var p := _houses[i]
		var key := p.group + "/" + p.model
		if (
			homes.has(key)
			or p.group in ["wahrzeichen", "oeffentlich"]
			or p.area_name == "HANDARBEIT"
		):
			_kept[i] = key
			continue
		var door: Dictionary = ShopMap.entrance(p)
		if door.is_empty():
			continue
		var at: Vector3 = door["pos"]
		for d: Vector2 in doors:
			if d.distance_to(Vector2(at.x, at.z)) < 3.0:
				_kept[i] = key


func _search(key: String, b: BlockFinder.Block, found: Array[Dictionary]) -> void:
	var lot := NightlifeModels.lot(key)
	var area := b.clear if not b.clear.is_empty() else b.polygon
	var n := b.polygon.size()
	for i: int in n:
		var from := b.polygon[i]
		var to := b.polygon[(i + 1) % n]
		if from.distance_to(to) < lot.size.x:
			continue
		var along := (to - from).normalized()
		var out := along.orthogonal()
		if Geometry2D.is_point_in_polygon((from + to) * 0.5 + out * 0.5, b.polygon):
			out = -out
		_edge(key, b, area, [from, to, out], found)


func _edge(
	key: String,
	b: BlockFinder.Block,
	area: PackedVector2Array,
	edge: Array,
	found: Array[Dictionary]
) -> void:
	var lot := NightlifeModels.lot(key)
	var from: Vector2 = edge[0]
	var to: Vector2 = edge[1]
	var out: Vector2 = edge[2]
	var rot := atan2(-out.x, -out.y)  # model −Z to the street
	var right := Vector2(cos(rot), -sin(rot))
	var length := from.distance_to(to)
	var s := 0.0
	while s <= length:
		var mid := from.lerp(to, s / length)
		s += STEP
		var o := mid + out * (lot.position.y - 0.1) - right * (lot.position.x + lot.size.x * 0.5)
		var xf := Transform3D(Basis(Vector3.UP, rot), Vector3(o.x, 0.0, o.y))
		var foot := BuildingOverrides.footprint_of(xf, lot)
		if not _inside(foot, area):
			continue
		if key.ends_with("ecke"):
			var side := o + right * (lot.end.x + CORNER_TOL)
			if (
				Geometry2D.is_point_in_polygon(side + out * -lot.position.y - out, area)
				or Geometry2D.is_point_in_polygon(side, area)
			):
				continue
		var gone := _gone(foot)
		if gone.has(-1) or not _open_front(xf, lot):
			continue
		var names: Array = gone.map(func(j: int) -> String: return _houses[j].model)
		var spot := {"key": key, "x": snappedf(o.x, 0.01), "z": snappedf(o.y, 0.01)}
		spot["rot"] = snappedf(rad_to_deg(rot), 0.01)
		spot["weg"] = names
		spot["mitten"] = gone.map(
			func(j: int) -> Array:
				var c := BuildingOverrides.centroid_of(_houses[j].footprint)
				return [snappedf(c.x, 0.01), snappedf(c.y, 0.01)]
		)
		spot["gebiet"] = b.area_name
		spot["cost"] = gone.size() + absf(s - length * 0.5) / length * 0.1
		found.append(spot)


static func _inside(foot: PackedVector2Array, area: PackedVector2Array) -> bool:
	for p: Vector2 in foot:
		if not Geometry2D.is_point_in_polygon(p, area):
			return false
	return Geometry2D.clip_polygons(foot, area).is_empty()


func _open_front(xf: Transform3D, lot: Rect2) -> bool:
	var strip := Rect2(lot.position.x + 1.0, lot.position.y - FRONT, lot.size.x - 2.0, FRONT - 0.2)
	var front := BuildingOverrides.footprint_of(xf, strip)
	return not _houses.any(
		func(h: GlbPlacement) -> bool:
			return not h.footprint.is_empty() and GlbPlacement.overlaps_one(front, h.footprint)
	)


## Buildings [param foot] would replace; contains -1 if one of them must stay.
func _gone(foot: PackedVector2Array) -> Array[int]:
	var out: Array[int] = []
	for i: int in _houses.size():
		if (
			_houses[i].footprint.is_empty()
			or not GlbPlacement.overlaps_one(foot, _houses[i].footprint)
		):
			continue
		if _kept.has(i):
			return [-1]
		out.append(i)
	return out


## The cheapest spots, not two in the same corner of the city.
static func _spread(found: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in found:
		var at := Vector2(f["x"], f["z"])
		var near := out.any(
			func(o: Dictionary) -> bool: return at.distance_to(Vector2(o["x"], o["z"])) < 40.0
		)
		if not near:
			out.append(f)
		if out.size() >= BEST:
			break
	return out
