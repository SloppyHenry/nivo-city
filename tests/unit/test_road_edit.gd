extends "res://tests/test_case.gd"
## Network editing on map data, windows/cells, area decomposition.


func _map() -> MapData:
	var m := MapData.new()
	m.nodes = [
		{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0},
		{"id": 1, "x": 100.0, "z": 0.0, "y": 0.0},
	]
	m.segments = [
		{"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "name": "", "points": []}
	]
	return m


func test_add_polyline_snaps_to_node_and_splits_segment() -> void:
	var m := _map()
	var line := PackedVector2Array([Vector2(50, 40), Vector2(50, 0)])
	var res := RoadEdit.add_polyline(m, line, "COLLECTOR")
	assert_false(res.is_empty())
	assert_eq(m.segments.size(), 3, "bestehende Straße geteilt, neue dazu")
	assert_eq(m.nodes.size(), 4)
	assert_true(RoadEdit.node_at(m, Vector2(50, 0)) >= 0)
	assert_eq(str(RoadEdit.segment_by_id(m, int(res["seg"]))["class"]), "COLLECTOR")


func test_add_polyline_to_existing_nodes_adds_no_node() -> void:
	var m := _map()
	var res := RoadEdit.add_polyline(
		m, PackedVector2Array([Vector2(0, 0), Vector2(50, 50), Vector2(100, 0)]), "LANE"
	)
	assert_false(res.is_empty())
	assert_eq(m.nodes.size(), 2)
	var seg := RoadEdit.segment_by_id(m, int(res["seg"]))
	assert_eq((seg["points"] as Array).size(), 1)


func test_split_keeps_inner_points_on_both_halves() -> void:
	var m := _map()
	m.segments[0]["points"] = [[30.0, 10.0, 0.0], [70.0, 10.0, 0.0]]
	var n := RoadEdit.split_at(m, 0, Vector2(50, 10))
	assert_true(n >= 0)
	assert_eq(m.segments.size(), 2)
	assert_eq((m.segments[0]["points"] as Array).size(), 1)
	assert_eq((m.segments[1]["points"] as Array).size(), 1)


func test_remove_segment_drops_orphan_nodes() -> void:
	var m := _map()
	var res := RoadEdit.remove_segment(m, 0)
	assert_false(res.is_empty())
	assert_eq(m.segments.size(), 0)
	assert_eq(m.nodes.size(), 0)


func test_set_class_changes_and_reports_line() -> void:
	var m := _map()
	assert_true(RoadEdit.set_class(m, 0, "GRID").is_empty(), "gleiche Klasse = nichts")
	var res := RoadEdit.set_class(m, 0, "MAIN")
	assert_false(res.is_empty())
	assert_eq(str(m.segments[0]["class"]), "MAIN")


func test_crossings_found_for_crossing_line() -> void:
	var m := _map()
	var hits := RoadEdit.crossings(m, PackedVector2Array([Vector2(50, -20), Vector2(50, 20)]))
	assert_eq(hits.size(), 1)
	assert_true(hits[0].distance_to(Vector2(50, 0)) < 0.01)


func test_diff_reports_changed_and_new_segments() -> void:
	var m := _map()
	var a := MapState.capture(m)
	RoadEdit.set_class(m, 0, "MAIN")
	RoadEdit.add_polyline(m, PackedVector2Array([Vector2(0, 0), Vector2(0, 60)]), "GRID")
	var b := MapState.capture(m)
	assert_eq(RoadDiff.lines(a, a).size(), 0)
	assert_true(RoadDiff.lines(a, b).size() >= 2)


func test_history_restores_nodes_and_segments() -> void:
	var m := _map()
	var h := BuildHistory.new()
	var before := MapState.capture(m)
	RoadEdit.add_polyline(m, PackedVector2Array([Vector2(50, 40), Vector2(50, 0)]), "GRID")
	h.record("Straße", before, MapState.capture(m))
	MapState.restore(m, h.undo())
	assert_eq(m.segments.size(), 1)
	assert_eq(m.nodes.size(), 2)
	MapState.restore(m, h.redo())
	assert_eq(m.segments.size(), 3)


func test_windows_are_cell_aligned_and_cover_dirty_cells() -> void:
	var dirty := RoadRebuild.dirty_cells([PackedVector2Array([Vector2(10, 10), Vector2(150, 30)])])
	var wins := RoadRebuild.windows(dirty)
	assert_true(wins.size() >= 2)
	for w: Rect2 in wins:
		assert_eq(fmod(w.position.x, RoadStore.CELL), 0.0)
		assert_eq(fmod(w.size.y, RoadStore.CELL), 0.0)
	for c: Vector2i in dirty:
		var hit := false
		for w: Rect2 in wins:
			if w.encloses(RoadStore.cell_rect(c)):
				hit = true
		assert_true(hit, "Zelle %s liegt in einem Fenster" % c)


func _quad_surface(x0: float, z0: float, x1: float, z1: float) -> StreetMesher.Surface:
	var s := StreetMesher.Surface.new()
	s.add_quad(Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1))
	return s


func test_cell_split_keeps_total_area() -> void:
	var s := _quad_surface(-10, -5, 75, 40)
	var parts := SurfaceCells.split(s, 32.0)
	var sum := 0.0
	for c: Vector2i in parts:
		sum += RoadSurfaces.area_of(parts[c])
	assert_true(parts.size() >= 6)
	assert_true(absf(sum - 85.0 * 45.0) < 0.5)


## A surface with UVs of its own (distance from the middle of a path) keeps them when it is cut.
func test_cut_surfaces_keep_their_own_uvs() -> void:
	var s := _quad_surface(-10, -5, 75, 40)
	for i: int in 4:
		s.uvs[i] = Vector2(s.verts[i].z * 0.1 + 3.0, 1.0)
	var hole := PackedVector2Array([Vector2(1, 1), Vector2(9, 1), Vector2(9, 9), Vector2(1, 9)])
	var rect := Rect2(20, 10, 40, 20)
	var all: Array = SurfaceCells.split(s, 32.0).values()
	all.append(SurfaceCells.to_rect(s, rect))
	all.append(SurfaceCells.outside_rect(s, rect))
	all.append(SurfaceCells.minus_polygons(s, [hole], Rect2(1, 1, 8, 8)))
	for part: StreetMesher.Surface in all:
		assert_true(part.verts.size() > 0)
		for i: int in part.verts.size():
			var want := Vector2(part.verts[i].z * 0.1 + 3.0, 1.0)
			assert_true(part.uvs[i].distance_to(want) < 1e-3, "%s at %s" % [part.uvs[i], want])


func test_to_rect_and_outside_rect_partition_the_surface() -> void:
	var s := _quad_surface(0, 0, 100, 60)
	var r := Rect2(20, 10, 40, 30)
	var inside := RoadSurfaces.area_of(SurfaceCells.to_rect(s, r))
	var outside := RoadSurfaces.area_of(SurfaceCells.outside_rect(s, r))
	assert_true(absf(inside - 1200.0) < 0.5)
	assert_true(absf(inside + outside - 6000.0) < 0.5)


func test_minus_polygons_removes_footprint() -> void:
	var s := _quad_surface(0, 0, 40, 40)
	var hole := PackedVector2Array(
		[Vector2(10, 10), Vector2(30, 10), Vector2(30, 30), Vector2(10, 30)]
	)
	var out := SurfaceCells.minus_polygons(s, [hole], Rect2(10, 10, 20, 20))
	assert_true(absf(RoadSurfaces.area_of(out) - (1600.0 - 400.0)) < 0.5)


## The front of a curb over a cell border: seen from above it has no area, yet none of it gets lost.
func test_upright_faces_stay_when_cells_are_split() -> void:
	var s := StreetMesher.Surface.new()
	var lo := [Vector3(507.4741, 7.6474, -549.6175), Vector3(530.5494, 7.5275, -549.3638)]
	var up := Vector3(0.0, 0.08, 0.0)
	s.add_tri(lo[1], lo[0] + up, lo[0])
	s.add_tri(lo[1], lo[1] + up, lo[0] + up)
	var whole := _front(s)
	assert_true(whole.z < -1.8, "faces the roadway")
	var sum := Vector3.ZERO
	var parts := SurfaceCells.split(s, 32.0)
	for c: Vector2i in parts:
		sum += _front(parts[c])
	assert_true(sum.is_equal_approx(whole), "%s instead of %s" % [sum, whole])
	var r := Rect2(510.0, -560.0, 9.0, 20.0)
	var both := _front(SurfaceCells.to_rect(s, r)) + _front(SurfaceCells.outside_rect(s, r))
	assert_true(both.is_equal_approx(whole), "%s instead of %s" % [both, whole])


## Sum of the front normals, as long as the area of their triangles.
func _front(surf: StreetMesher.Surface) -> Vector3:
	var sum := Vector3.ZERO
	for t: int in range(0, surf.indices.size(), 3):
		var a := surf.verts[surf.indices[t]]
		var b := surf.verts[surf.indices[t + 1]]
		var c := surf.verts[surf.indices[t + 2]]
		sum += (c - a).cross(b - a) * 0.5
	return sum


## All fronts of curbs of the bundled city are still there after the split into cells.
func test_no_front_of_a_curb_is_missing_in_the_city() -> void:
	var basis := PlanBasis.of(CityBuildings.PLAN)
	var curb := StreetMesher.build(basis.graph, basis.plan).curb
	var whole := _upright_area(curb)
	assert_true(whole > 1000.0, "the city has curbs")
	var sum := 0.0
	var parts := SurfaceCells.split(curb, RoadStore.CELL)
	for c: Vector2i in parts:
		sum += _upright_area(parts[c])
	assert_true(absf(sum - whole) < whole * 0.001, "%.1f of %.1f m2" % [sum, whole])


func _upright_area(surf: StreetMesher.Surface) -> float:
	var sum := 0.0
	for t: int in range(0, surf.indices.size(), 3):
		var a := surf.verts[surf.indices[t]]
		var b := surf.verts[surf.indices[t + 1]]
		var c := surf.verts[surf.indices[t + 2]]
		if StreetClip.is_upright(a, b, c):
			sum += (b - a).cross(c - a).length() * 0.5
	return sum


## The fronts of the curbs look at the roadway, so they are lit from there.
func test_fronts_of_curbs_face_the_roadway() -> void:
	var s := StreetMesher.Surface.new()
	var lo := [Vector3(507.4741, 7.6474, -549.6175), Vector3(530.5494, 7.5275, -549.3638)]
	s.add_tri(lo[1], lo[0] + Vector3(0.0, 0.08, 0.0), lo[0])
	for n: Vector3 in TerrainMesh.normals(s.verts, s.indices):
		assert_true(n.z < -0.99, "roadway at smaller z, normal %s" % n)
	var flat := _quad_surface(0, 0, 4, 4)
	for n: Vector3 in TerrainMesh.normals(flat.verts, flat.indices):
		assert_eq(n, Vector3.UP)


## Where streets overlap, a front loses only what lies on the other roadway.
func test_a_crossing_roadway_cuts_the_front_of_a_curb() -> void:
	var s := StreetMesher.Surface.new()
	s.add_tri(Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(10, 0.08, 0))
	s.add_tri(Vector3(0, 0, 0), Vector3(10, 0.08, 0), Vector3(0, 0.08, 0))
	var road := StreetClip.surface_tris(_quad_surface(4, -5, 7, 5))
	var beside := StreetClip.surface_tris(_quad_surface(0, 0, 10, 5))
	for native: bool in [true, false]:
		StreetClipRust.enabled = native
		var left := StreetClip.clip_surface(s, road)
		assert_true(absf(_front(left).z / _front(s).z - 0.7) < 0.001, "3 of 10 m are gone")
		assert_eq(StreetClip.clip_surface(s, beside).tris, 2, "a front along the edge stays")
	StreetClipRust.enabled = true
