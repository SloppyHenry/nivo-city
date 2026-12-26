extends "res://tests/test_case.gd"
## The dedicated server and the games of its guests have the same street heights, on the hills
## of Nivo as well as on a map of one's own with a bridge and an underpass. The game side runs
## through its build mode classes ([RoadEditor], [RoadStore]), the server through
## [ServerStreets].

## Allowed difference (m): what the 2 cm grid of `verkehr` leaves.
const TOL := 0.02
## Distance of the compared points along a lane (m).
const EVERY := 12.0


## Road surface as a game shows it: flat streets first, then the terrain comes in.
func _game(root: Node, map: MapData) -> Dictionary:
	var streets := StreetBuilder.new()
	root.add_child(streets)
	if streets.graph == null:
		streets.build()
	var store := RoadStore.new()
	root.add_child(store)
	store.adopt(streets)
	while not store.is_ready():
		OS.delay_msec(5)
		store.poll()
	var editor := RoadEditor.new()
	editor.setup(map, BuildHistory.new(), store)
	var field := TerrainCodec.decode(map.terrain)
	editor.follow.set_field(field)
	editor.ground = field
	editor.terrain_changed(field.area().get_center(), 0, field.area())
	editor.process(true)
	var road := RoadHeight.new()
	road.use_store(store, editor)
	var graph := GraphHeights.patched(streets.graph, editor.plan)
	return {"road": road, "graph": graph, "nodes": [streets, store], "editor": editor}


## Points (at street height) along all streets of [param graph], on both lanes.
static func _points(graph: StreetGraph) -> PackedVector3Array:
	var out := PackedVector3Array()
	for e: StreetGraph.Edge in graph.edges:
		for i: int in e.points.size() - 1:
			var a := e.points[i]
			var b := e.points[i + 1]
			var side := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized() * 1.7
			for k: int in ceili(a.distance_to(b) / EVERY):
				var p := a.lerp(b, k * EVERY / a.distance_to(b))
				out.append_array([p + side, p - side])
	return out


func _compare(map: MapData, dir: String, lowest_top: float) -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	MapSource.active_dir = dir
	MapSource.reset()
	var game := _game(root, map)
	var server := ServerStreets.create(MapSource.LEGACY_PLAN)
	var road := RoadHeight.new()
	road.use_surfaces(server.surfaces, server.ground)
	assert_eq(server.graph.edges.size(), (game["graph"] as StreetGraph).edges.size(), "Straßen")
	var shown: RoadHeight = game["road"]
	var worst := 0.0
	var top := 0.0
	var where := Vector3.ZERO
	var n := 0
	for p: Vector3 in _points(game["graph"]):
		var a := shown.height_at(p.x, p.z, p.y)
		var b := road.height_at(p.x, p.z, p.y)
		assert_eq(is_nan(a), is_nan(b), "Fahrbahn bei %s" % p)
		if is_nan(a) or is_nan(b):
			continue
		n += 1
		top = maxf(top, a)
		if absf(a - b) > worst:
			worst = absf(a - b)
			where = p
	for x: int in range(-1000, 1001, 250):
		for z: int in range(-600, 1001, 200):
			var off := absf(shown.ground_at(x, z) - road.ground_at(x, z))
			assert_true(off <= TOL, "Gelände bei %d, %d: %.2f m" % [x, z, off])
	print("    %d Punkte, höchster %.1f m, größter Unterschied %.3f m" % [n, top, worst])
	assert_true(n > 40, "genug Punkte verglichen: %d" % n)
	assert_true(top > lowest_top, "es geht bergauf: %.1f m" % top)
	assert_true(worst <= TOL, "Straße bei %s: %.2f m Unterschied" % [where, worst])
	(game["editor"] as RoadEditor).shutdown()
	for node: Node in game["nodes"]:
		node.free()
	MapSource.active_dir = ""
	MapSource.reset()


func test_nivo_has_the_same_heights_on_the_server() -> void:
	_compare(MapStore.load_map(MapSource.NEONTAL_DIR), "", 5.0)


## The generated town with a hill, a bridge across its streets and a tunnel below them.
func _hilly_town() -> MapData:
	var map := TestTownMap.create()
	map.map_name = "Hügelstadt"
	var field := HeightField.create(map.bounds.grow(BuildTerrain.MARGIN))
	var brush := TerrainBrush.new()
	brush.field = field
	brush.radius = 80.0
	for _i: int in 40:
		brush.stamp(Vector2(180.0, 180.0))
	map.terrain = TerrainCodec.encode(field)
	_line(map, 45.0, 7.0, StreetKind.BRIDGE)
	_line(map, -45.0, -8.0, StreetKind.TUNNEL)
	return map


## A street along [param z] past the whole town, [param y] m high in the middle.
func _line(map: MapData, z: float, y: float, kind: int) -> void:
	var a := map.nodes.size()
	map.nodes.append({"id": a, "x": -420.0, "z": z, "y": 0.0})
	map.nodes.append({"id": a + 1, "x": 420.0, "z": z, "y": 0.0})
	TestTownMap._street(map, a, a + 1, "GRID")
	var street: Dictionary = map.segments[map.segments.size() - 1]
	street[SegmentProfile.KEY] = [[0.0, 0.0], [130.0, y], [710.0, y], [840.0, 0.0]]
	StreetKind.set_forced(street, kind)


func test_own_map_with_bridge_and_underpass() -> void:
	var dir := TestTownMap.DIR + "_huegel"
	var saved := MapStore.save_map(_hilly_town(), dir)
	assert_true(saved, "; ".join(MapStore.last_errors))
	if saved:
		_compare(MapStore.load_map(dir), dir, 6.0)
		_levels(dir)
	TestTmp.clean()


## Where the bridge and the tunnel cross a street, each level has its own height.
func _levels(dir: String) -> void:
	MapSource.active_dir = dir
	var server := ServerStreets.create(MapSource.LEGACY_PLAN)
	var road := RoadHeight.new()
	road.use_surfaces(server.surfaces, server.ground)
	assert_almost_eq(road.height_at(-88.0, 45.0, 7.0), 7.0, 0.3, "auf der Brücke")
	assert_almost_eq(road.height_at(-88.0, -45.0, -8.0), -8.0, 0.3, "im Tunnel")
	# The street in between lies near the ground, a little up where it climbs towards the hill.
	assert_almost_eq(road.height_at(-88.0, 45.0, 0.0), 1.0, 1.2, "unter der Brücke")
	assert_almost_eq(road.height_at(-88.0, -45.0, 0.0), 1.0, 1.2, "über dem Tunnel")
	MapSource.active_dir = ""
	MapSource.reset()


## Loading builds the streets on their hills once as a whole; the map editor rebuilds windows
## first and the whole after them. Both must end with the same streets (1 mm, see
## [RoadCellCompare]).
func test_loading_builds_the_same_streets_as_editing() -> void:
	var map := _hilly_town()
	var streets := StreetBuilder.new()
	streets.plan = MapPlan.to_plan(map, GroundHeight.new())
	streets.graph = StreetGraph.build(streets.plan)
	var follow := TerrainFollow.new()
	follow.set_field(TerrainCodec.decode(map.terrain))
	var plan := MapPlan.to_plan(map, follow.field)
	follow.apply(plan)
	var store := RoadStore.new()
	var once := _whole(store, plan, follow.field)
	var changed := TerrainQueue.changed_cells(streets.plan, plan)
	assert_true(changed.size() > 0, "the hill moves streets")
	RoadRebuild.new().run(store, plan, follow.field, changed)
	var twice := _whole(store, plan, follow.field)
	assert_true(once.size() > 10, "streets built")
	var all := once.duplicate()
	all.merge(twice)
	var bad := 0
	for c: Vector2i in all:
		if not RoadCellCompare.same(once.get(c, {}), twice.get(c, {})):
			bad += 1
	assert_eq(bad, 0, "cells that differ")
	streets.free()
	store.free()


## Cells of [param store] after a whole build ([RoadExact]) on top of them.
static func _whole(store: RoadStore, plan: StreetPlanData, ground: GroundHeight) -> Dictionary:
	var p := RoadExact.Pass.new()
	p.plan = plan
	p.ground = ground
	p.cells = store.cells.duplicate()
	RoadExact.run(p)
	var out := p.cells.duplicate()
	out.merge(p.diff, true)
	return out
