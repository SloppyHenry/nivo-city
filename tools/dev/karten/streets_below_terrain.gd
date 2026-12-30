@warning_ignore_start(
	"untyped_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument"
)
extends SceneTree
## Looks for terrain lying on streets and sidewalks ([StreetBed]): opens maps in the map editor
## and compares every street surface with the drawn terrain, without and with the bed, then again
## after a street was rebuilt and a river was drawn and undone. Untyped (--script).
##   godot --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/streets_below_terrain.gd <map folder in user://karten | city>
## Lines "BED <step> …"; ends with 1 if terrain lies on a street.

## Terrain less than this below a street would flicker (m).
const LEAST := -0.03

var bm = null
var _bad := 0


func _initialize() -> void:
	var map: String = OS.get_cmdline_user_args()[-1]
	MapSource.active_dir = "" if map == "city" else "user://karten/" + map
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i in 200:
		await process_frame
	bm = current_scene.get_node("BuildMode")
	TestKarte.setup(bm, "street_bed")
	await _calm()
	_count("loaded")
	var editor = bm.roads.editor
	var best = null
	for s in bm.map.segments:
		if best == null or _length(s) > _length(best):
			best = s
	var other = "MAIN" if str(best["class"]) != "MAIN" else "COLLECTOR"
	editor.apply("Street", RoadEdit.set_class.bind(bm.map, int(best["id"]), other))
	await _calm()
	_count("street rebuilt")
	var line := MapGeometry.polyline(best, MapGeometry.node_index(bm.map))
	var water = bm.input_handler.water
	water.width = 30.0
	water.points = PackedVector2Array(
		[line[0] + Vector2(-150, 40), line[0], line[0] + Vector2(150, 40)]
	)
	water.finish_river()
	await _calm()
	_count("river")
	bm.undo()
	await _calm()
	_count("river undone")
	TestKarte.cleanup()
	quit(1 if _bad > 0 else 0)


func _length(s) -> float:
	var pts := MapGeometry.polyline(s, MapGeometry.node_index(bm.map))
	return pts[0].distance_to(pts[-1]) if str(s["class"]) in ["GRID", "COLLECTOR", "MAIN"] else 0.0


func _calm() -> void:
	var quiet := 0
	while quiet < 60:
		await process_frame
		var busy: bool = (
			not bm.roads.store.is_ready()
			or bm.terrain.is_busy()
			or bm.terrain.view.is_busy()
			or bm.roads.editor.is_busy()
			or bm.houses.resettle.is_busy()
		)
		quiet = 0 if busy else quiet + 1


## The terrain has a hole at the mouth of a tunnel.
func _at_portal(at: Vector2) -> bool:
	var idx = bm.terrain.view.fine_plan.kind_index
	for p in idx.portals if idx != null else []:
		if at.distance_to(Vector2(p["pos"].x, p["pos"].z)) < TerrainLayers.BACK:
			return true
	return false


func _count(step: String) -> void:
	var bed = bm.terrain.view.bed
	for drawn in [false, true]:
		var area := 0.0
		var above := 0.0
		var spots := []
		for t in bed.tiles():
			var got = bed.above(t, LEAST if drawn else 0.0, drawn)
			area += got[0]
			above += got[1]
			if got[1] > 0.0 and not _at_portal(Vector2(got[2], got[3])):
				spots.append([snappedf(got[4], 0.01), Vector2(got[2], got[3]).snappedf(0.1)])
		spots.sort()
		spots.reverse()
		print(
			(
				"BED %s, %s: %.0f m² street, %.1f m² below terrain, %d tiles %s"
				% [
					step,
					"drawn" if drawn else "without bed",
					area,
					above,
					spots.size(),
					spots.slice(0, 6)
				]
			)
		)
		if drawn:
			_bad += spots.size()
