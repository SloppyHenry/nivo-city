extends SceneTree
## Uncovers the Vela at the harbour of Neontal and digs the harbour basins (map key
## `gelaende.hafenbecken`): river, basins and quay area at 0 m, softly and unevenly up to the
## old ground around them; in the south the river ends at a steep hillside. Changes only the
## height grid and the basins of the map. Runs once: a map with basins is refused.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/hafen_becken.gd [von=<map folder>] [nach=<map folder>]

const WORLD := "res://resources/world/world_map.json"
## Outline and depth: basin between crane pier and container quay, berth of the cruise quay
## (25 m wide), berth of the container quay (18 m wide).
const BASINS := [
	[
		[-1000.0, -50.0],
		[-810.0, -50.0],
		[-810.0, 115.0],
		[-972.0, 115.0],
		[-972.0, 36.0],
		[-1008.0, 36.0],  # into the full depth of the river: no sill in the mouth
		3.5
	],
	[[-912.4, -240.0], [-952.4, -138.0], [-975.7, -147.1], [-935.7, -249.1], 4.5],
	[[-1007.5, 195.0], [-1007.5, 405.0], [-1025.5, 405.0], [-1025.5, 195.0], 4.5],
]
## Land at 0 m between the quays.
const YARD: Array[Vector2] = [
	Vector2(-905, -262),
	Vector2(-870, -262),
	Vector2(-850, -150),
	Vector2(-795, -110),
	Vector2(-780, -60),
	Vector2(-780, 128),
	Vector2(-790, 150),
	Vector2(-790, 392),
	Vector2(-880, 398),
	Vector2(-960, 408),
	Vector2(-1040, 408),
	Vector2(-1040, 0),
]
## The river ends here (z); behind it the old ground rises within [constant STEEP] m.
const END_Z := 409.0
const STEEP := 28.0
## Behind the portal (middle, half width) it rises at once.
const PORTAL := Vector2(-1045.0, 46.0)
## Flat strip beside the river and usual length of the slope behind it in m.
const BANK := 12.0
const SLOPE := 50.0
const UNEVEN := 14.0

var _river := PackedVector2Array()
var _half := 0.0
var _noise := FastNoiseLite.new()


func _initialize() -> void:
	var from := "res://resources/karten/neontal"
	var to := from
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("von="):
			from = a.trim_prefix("von=")
		elif a.begins_with("nach="):
			to = a.trim_prefix("nach=")
	var map := MapStore.load_map(from)
	if map == null or map.terrain.has(HarbourBasins.KEY):
		printerr("hafen_becken.gd: no map or basins already there: ", MapStore.last_errors)
		quit(1)
		return
	_load_river()
	_noise.seed = 574
	_noise.frequency = 1.0 / 70.0
	var f := TerrainCodec.decode(map.terrain)
	_lower(f)
	for b: Array in BASINS:
		var pts := PackedVector2Array()
		for p: Array in b.slice(0, -1):
			pts.append(Vector2(p[0], p[1]))
		f.waters.harbours.add(pts, b[-1])
	map.terrain = TerrainCodec.encode(f)
	print("HAFEN ", "written" if _save(map, to) else "failed")
	quit()


## Like [method MapStore.save_map], but without an empty list of stops (the shipped map has none).
static func _save(map: MapData, dir: String) -> bool:
	var doc: Dictionary = JSON.parse_string(MapStore.to_text(map))
	if map.stops.is_empty():
		doc.erase("haltepunkte")
	return MapStore.save_text(JSON.stringify(doc, "\t", false), dir)


func _load_river() -> void:
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WORLD))
	var vela: Dictionary = world["rivers"][0]
	_half = float(vela["width"]) * 0.5
	for p: Array in vela["points"]:
		if float(p[1]) < END_Z and Vector2(p[0], p[1]).length() < 1400.0:
			_river.append(Vector2(p[0], p[1]))
		elif _river.size() > 1 and float(p[1]) >= END_Z:
			var a := _river[_river.size() - 1]
			_river.append(a.lerp(Vector2(p[0], p[1]), (END_Z - a.y) / (float(p[1]) - a.y)))
			break


func _lower(f: HeightField) -> void:
	var changed := 0
	var most := 0.0
	for i: int in f.heights.size():
		var old := f.heights[i]
		var p := f.center_of(i % f.cols, i / f.cols)
		if old <= 0.0 or p.x > -400.0:
			continue
		var d := minf(_to_river(p), _to_yard(p))
		var slope := SLOPE + UNEVEN * _noise.get_noise_2d(p.x, p.y) * 2.0
		if p.y > END_Z:
			slope = lerpf(STEEP, SLOPE, smoothstep(-1000.0, -950.0, p.x))
			var beside := absf(p.x - PORTAL.x) - PORTAL.y
			slope = lerpf(4.0, slope, smoothstep(0.0, 40.0, beside))
		var h := old * smoothstep(0.0, slope, d)
		if h < old:
			changed += 1
			most = maxf(most, old - h)
		f.heights[i] = h
	print("HAFEN cells=%d deepest cut=%.1f m" % [changed, most])


## Distance to the flat strip along the open river; beyond its end only the way south counts.
func _to_river(p: Vector2) -> float:
	var best := INF
	for i: int in _river.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, _river[i], _river[i + 1])
		best = minf(best, p.distance_to(q))
	best = maxf(best - _half - BANK, 0.0)
	return best if p.y <= END_Z else maxf(best, p.y - END_Z)


func _to_yard(p: Vector2) -> float:
	var yard := PackedVector2Array(YARD)
	if Geometry2D.is_point_in_polygon(p, yard):
		return 0.0
	var best := INF
	for i: int in yard.size():
		var q := Geometry2D.get_closest_point_to_segment(p, yard[i], yard[(i + 1) % yard.size()])
		best = minf(best, p.distance_to(q))
	return best
